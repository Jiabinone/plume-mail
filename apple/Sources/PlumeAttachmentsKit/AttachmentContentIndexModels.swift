import Foundation
import PlumeModels

public enum AttachmentIndexStatus: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case indexed
    case noText = "no_text"
    case skippedUnsafe = "skipped_unsafe"
    case skippedUnsupported = "skipped_unsupported"
    case skippedTooLarge = "skipped_too_large"
    case failed
}

public enum AttachmentExtractionMethod: String, Codable, Sendable, Equatable, Hashable, CaseIterable {
    case nativeText = "native_text"
    case visionOCR = "vision_ocr"
}

public enum AttachmentContentLimits: Sendable {
    public static let maxInputBytes: Int = 15 * 1024 * 1024
    public static let maxExtractedChars: Int = 120_000
    public static let maxPdfPages: Int = 150
    public static let maxOcrPdfPages: Int = 12
    public static let maxOcrImageDimension: Int = 2048
    public static let minOcrConfidence: Float = 0.25
    public static let minNativePdfCharsBeforeOcrFallback: Int = 12
    public static let defaultSnippetLength: Int = 140
    public static let maxDetailPreviewChars: Int = 4_000
}

public struct AttachmentContentRecord: Codable, Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public var filename: String
    public var contentType: String
    public var extractedText: String
    public var characterCount: Int
    public var pageCount: Int?
    public var status: AttachmentIndexStatus
    public var indexedAtTs: Int64
    public var extractionMethod: AttachmentExtractionMethod?
    public var ocrPageCount: Int?

    public init(
        id: String,
        filename: String,
        contentType: String,
        extractedText: String,
        characterCount: Int? = nil,
        pageCount: Int? = nil,
        status: AttachmentIndexStatus,
        indexedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        extractionMethod: AttachmentExtractionMethod? = nil,
        ocrPageCount: Int? = nil
    ) {
        self.id = id
        self.filename = filename
        self.contentType = contentType
        self.extractedText = extractedText
        self.characterCount = characterCount ?? extractedText.count
        self.pageCount = pageCount
        self.status = status
        self.indexedAtTs = indexedAtTs
        self.extractionMethod = extractionMethod
        self.ocrPageCount = ocrPageCount
    }
}

public struct AttachmentContentMatch: Sendable, Equatable, Hashable {
    public let recordId: String
    public let snippet: String
    /// UTF-16 offset and length inside `snippet` for safe highlighting across CJK and emoji.
    public let matchLocation: Int
    public let matchLength: Int
    public let matchCount: Int
    public let extractionMethod: AttachmentExtractionMethod?
    public let ocrPageCount: Int?

    public var matchRangeInSnippet: Range<Int> {
        matchLocation..<(matchLocation + matchLength)
    }

    public init(
        recordId: String,
        snippet: String,
        matchLocation: Int,
        matchLength: Int,
        matchCount: Int,
        extractionMethod: AttachmentExtractionMethod? = nil,
        ocrPageCount: Int? = nil
    ) {
        self.recordId = recordId
        self.snippet = snippet
        self.matchLocation = max(0, matchLocation)
        self.matchLength = max(0, matchLength)
        self.matchCount = max(1, matchCount)
        self.extractionMethod = extractionMethod
        self.ocrPageCount = ocrPageCount
    }

    public func withProvenance(
        extractionMethod: AttachmentExtractionMethod?,
        ocrPageCount: Int?
    ) -> AttachmentContentMatch {
        AttachmentContentMatch(
            recordId: recordId,
            snippet: snippet,
            matchLocation: matchLocation,
            matchLength: matchLength,
            matchCount: matchCount,
            extractionMethod: extractionMethod,
            ocrPageCount: ocrPageCount
        )
    }

    /// Safely resolves the highlight range inside `target` (defaults to `snippet`), returning `nil` if empty or out of bounds.
    public func highlightRange(in target: String? = nil) -> Range<String.Index>? {
        let source = target ?? snippet
        guard matchLength > 0 else { return nil }
        let nsRange = NSRange(location: matchLocation, length: matchLength)
        return Range(nsRange, in: source)
    }
}

public struct AttachmentIndexStats: Sendable, Equatable, Hashable {
    public let indexedCount: Int
    public let noTextCount: Int
    public let totalCharacters: Int

    public init(indexedCount: Int, noTextCount: Int, totalCharacters: Int) {
        self.indexedCount = indexedCount
        self.noTextCount = noTextCount
        self.totalCharacters = totalCharacters
    }
}
