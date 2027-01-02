import Foundation
import PlumeModels

// MARK: - Attachment Catalog Digest Entry

/// Compact, bounded snapshot of an attachment in Attachments Hub used for
/// cross-language local pre-ranking and AI semantic Q&A prompting.
package struct AttachmentCatalogDigestEntry: Identifiable, Equatable, Codable, Sendable {
    package let id: String
    package let messageId: String
    package let filename: String
    package let contentType: String
    package let category: AttachmentCategory
    package let sizeBytes: Int64
    package let senderName: String
    package let senderAddr: String
    package let messageSubject: String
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
        senderName: String,
        senderAddr: String,
        messageSubject: String,
        excerpt: String,
        isIndexedContent: Bool,
        detectedLanguage: String = "en"
    ) {
        self.id = id
        self.messageId = messageId
        self.filename = filename
        self.contentType = contentType
        self.category = category
        self.sizeBytes = max(0, sizeBytes)
        self.senderName = senderName
        self.senderAddr = senderAddr
        self.messageSubject = messageSubject
        self.excerpt = excerpt
        self.isIndexedContent = isIndexedContent
        self.detectedLanguage = detectedLanguage
    }

    package var displaySender: String {
        let trimmed = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? senderAddr : trimmed
    }

    package func formattedSize(localeCode: String) -> String {
        AttachmentSizeFormatter.format(
            bytes: UInt64(max(0, sizeBytes)),
            localeCode: localeCode
        )
    }
}

// MARK: - Ranked Semantic Match Card Model

/// Ranked attachment hit produced by local hybrid search or upgraded by live AI semantic Q&A.
package struct AttachmentSemanticMatch: Identifiable, Equatable, Codable, Sendable {
    package let id: String
    package let citationIndex: Int
    package let attachmentId: String
    package let messageId: String
    package let filename: String
    package let category: AttachmentCategory
    package let senderDisplay: String
    package let relevanceScore: Int
    package let detectedDocLanguage: String
    package let matchReasonBilingual: String
    package let originalExcerpt: String
    package let translatedEvidenceExcerpt: String
    package let factBadges: [String]
    package let isFromAi: Bool

    package init(
        id: String? = nil,
        citationIndex: Int,
        attachmentId: String,
        messageId: String,
        filename: String,
        category: AttachmentCategory,
        senderDisplay: String,
        relevanceScore: Int,
        detectedDocLanguage: String,
        matchReasonBilingual: String,
        originalExcerpt: String,
        translatedEvidenceExcerpt: String,
        factBadges: [String],
        isFromAi: Bool
    ) {
        self.id = id ?? "\(attachmentId)#\(citationIndex)"
        self.citationIndex = max(1, citationIndex)
        self.attachmentId = attachmentId
        self.messageId = messageId
        self.filename = filename
        self.category = category
        self.senderDisplay = senderDisplay
        self.relevanceScore = min(100, max(0, relevanceScore))
        self.detectedDocLanguage = detectedDocLanguage
        self.matchReasonBilingual = matchReasonBilingual
        self.originalExcerpt = originalExcerpt
        self.translatedEvidenceExcerpt = translatedEvidenceExcerpt
        self.factBadges = factBadges
        self.isFromAi = isFromAi
    }
}

// MARK: - Semantic Search & Grounded Q&A Report

/// Complete cross-language semantic retrieval and grounded multi-file Q&A result.
package struct AttachmentSemanticSearchReport: Equatable, Codable, Sendable {
    package let query: String
    package let detectedQueryLanguage: String
    package let expandedTerms: [String]
    package let directBilingualAnswer: String
    package let matches: [AttachmentSemanticMatch]
    package let scannedCount: Int
    package let indexedCount: Int
    package let isAiEnriched: Bool
    package let generatedAt: Date

    package init(
        query: String,
        detectedQueryLanguage: String,
        expandedTerms: [String],
        directBilingualAnswer: String,
        matches: [AttachmentSemanticMatch],
        scannedCount: Int,
        indexedCount: Int,
        isAiEnriched: Bool,
        generatedAt: Date = Date()
    ) {
        self.query = query
        self.detectedQueryLanguage = detectedQueryLanguage
        self.expandedTerms = expandedTerms
        self.directBilingualAnswer = directBilingualAnswer
        self.matches = matches
        self.scannedCount = max(0, scannedCount)
        self.indexedCount = max(0, indexedCount)
        self.isAiEnriched = isAiEnriched
        self.generatedAt = generatedAt
    }
}

// MARK: - Quick Starter Prompt

/// Curated cross-language starter prompt displayed before the user enters a custom query.
package struct AttachmentSemanticStarterPrompt: Identifiable, Equatable, Sendable {
    package let id: String
    package let icon: String
    package let label: String
    package let query: String

    package init(id: String, icon: String, label: String, query: String) {
        self.id = id
        self.icon = icon
        self.label = label
        self.query = query
    }
}
