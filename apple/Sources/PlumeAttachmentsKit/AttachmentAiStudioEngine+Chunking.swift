import Foundation
import PlumeModels

/// Sequential translation chunk slice for progressive long-document translation.
public struct AttachmentTranslationChunk: Sendable, Equatable, Identifiable {
    public var id: Int { chunkIndex }
    public let chunkIndex: Int
    public let totalChunks: Int
    public let startParagraphIndex: Int
    public let paragraphs: [String]

    public init(
        chunkIndex: Int,
        totalChunks: Int,
        startParagraphIndex: Int,
        paragraphs: [String]
    ) {
        self.chunkIndex = chunkIndex
        self.totalChunks = totalChunks
        self.startParagraphIndex = startParagraphIndex
        self.paragraphs = paragraphs
    }
}

/// Planned multi-chunk breakdown for a long attachment document.
public struct AttachmentChunkedPlan: Sendable, Equatable {
    public let allParagraphs: [String]
    public let chunks: [AttachmentTranslationChunk]
    public let wasTruncated: Bool

    public init(
        allParagraphs: [String],
        chunks: [AttachmentTranslationChunk],
        wasTruncated: Bool
    ) {
        self.allParagraphs = allParagraphs
        self.chunks = chunks
        self.wasTruncated = wasTruncated
    }
}

extension AttachmentAiStudioEngine {
    public static let longDocMaxParagraphs = 84
    public static let longDocMaxTotalChars = 36_000
    public static let chunkMaxParagraphs = 18
    public static let chunkMaxChars = 8_000

    /// Splits `rawText` up to expanded long-document caps and partitions paragraphs into
    /// sequential translation chunks bounded by both `chunkMaxParagraphs` and `chunkMaxChars`.
    public static func planChunkedTranslation(
        _ rawText: String,
        maxParagraphs: Int = longDocMaxParagraphs,
        maxTotalChars: Int = longDocMaxTotalChars,
        chunkMaxParagraphs: Int = chunkMaxParagraphs,
        chunkMaxChars: Int = chunkMaxChars
    ) -> AttachmentChunkedPlan {
        let safeMaxParagraphs = max(1, maxParagraphs)
        let safeMaxTotalChars = max(1, maxTotalChars)
        let safeChunkMaxParagraphs = max(1, chunkMaxParagraphs)
        let safeChunkMaxChars = max(1, chunkMaxChars)

        let paragraphs = splitIntoParagraphs(
            rawText,
            maxParagraphs: safeMaxParagraphs,
            maxChars: safeMaxTotalChars
        )
        guard !paragraphs.isEmpty else {
            return AttachmentChunkedPlan(allParagraphs: [], chunks: [], wasTruncated: false)
        }

        let probeMaxParagraphs = safeMaxParagraphs == Int.max ? Int.max : safeMaxParagraphs + 1
        let probeMaxChars = safeMaxTotalChars > Int.max - 1_000 ? Int.max : safeMaxTotalChars + 1_000
        let probe = splitIntoParagraphs(
            rawText,
            maxParagraphs: probeMaxParagraphs,
            maxChars: probeMaxChars
        )
        let wasTruncated = probe != paragraphs

        var groupedSlices: [(start: Int, items: [String])] = []
        var currentStart = 0
        var currentItems: [String] = []
        var currentChars = 0

        for (idx, paragraph) in paragraphs.enumerated() {
            let wouldExceedCount = currentItems.count >= safeChunkMaxParagraphs
            let wouldExceedChars = !currentItems.isEmpty && (currentChars + paragraph.count > safeChunkMaxChars)
            if wouldExceedCount || wouldExceedChars {
                groupedSlices.append((start: currentStart, items: currentItems))
                currentStart = idx
                currentItems = [paragraph]
                currentChars = paragraph.count
            } else {
                if currentItems.isEmpty { currentStart = idx }
                currentItems.append(paragraph)
                currentChars += paragraph.count
            }
        }
        if !currentItems.isEmpty {
            groupedSlices.append((start: currentStart, items: currentItems))
        }

        let totalChunks = groupedSlices.count
        let chunks = groupedSlices.enumerated().map { idx, slice in
            AttachmentTranslationChunk(
                chunkIndex: idx,
                totalChunks: totalChunks,
                startParagraphIndex: slice.start,
                paragraphs: slice.items
            )
        }

        return AttachmentChunkedPlan(
            allParagraphs: paragraphs,
            chunks: chunks,
            wasTruncated: wasTruncated
        )
    }

    /// Merges one translated chunk response into `currentParagraphs` at `[chunk.startParagraphIndex ..< end]`
    /// while preserving all surrounding paragraphs untouched.
    public static func mergeTranslatedChunk(
        into currentParagraphs: [AttachmentBilingualParagraph],
        chunk: AttachmentTranslationChunk,
        translatedBody: String
    ) -> [AttachmentBilingualParagraph] {
        guard !chunk.paragraphs.isEmpty else { return currentParagraphs }
        let decoded = decodeTranslatedSegments(translatedBody, expectedCount: chunk.paragraphs.count)
        var updated = currentParagraphs

        for offset in 0..<chunk.paragraphs.count {
            let targetIndex = chunk.startParagraphIndex + offset
            guard targetIndex >= 0, targetIndex < updated.count else { continue }
            let original = updated[targetIndex].originalText
            let candidate = decoded[offset]?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolved = (candidate?.isEmpty == false) ? candidate! : original
            updated[targetIndex] = AttachmentBilingualParagraph(
                index: updated[targetIndex].index,
                originalText: original,
                translatedText: resolved
            )
        }

        return updated
    }
}
