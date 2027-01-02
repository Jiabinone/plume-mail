import CoreGraphics
import Foundation
import PlumeModels
import ImageIO
import PDFKit
import Vision

public enum AttachmentOcrLanguagePreset: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case autoMultilingual = "auto_multilingual"
    case cjkEnglish = "cjk_english"
    case japanese = "japanese"
    case korean = "korean"
    case european = "european"
    case germanFrenchSpanish = "de_fr_es"

    public var id: String { rawValue }

    public var visionLanguages: [String] {
        switch self {
        case .autoMultilingual: ["zh-Hans", "zh-Hant", "en-US", "ja-JP", "ko-KR", "de-DE", "fr-FR", "es-ES"]
        case .cjkEnglish: ["zh-Hans", "zh-Hant", "en-US"]
        case .japanese: ["ja-JP", "en-US"]
        case .korean: ["ko-KR", "en-US"]
        case .european: ["en-US", "de-DE", "fr-FR", "es-ES"]
        case .germanFrenchSpanish: ["de-DE", "fr-FR", "es-ES", "en-US"]
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        AttachmentOcrBilingualL10n.string("ocr_studio.preset.\(rawValue)", localeCode: localeCode)
    }
}

public struct AttachmentOcrPageBlock: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let pageNumber: Int
    public let text: String
    public let averageConfidence: Double
    public let lineCount: Int

    public var id: Int { pageNumber }
    public var rawText: String { text }

    public init(pageNumber: Int, text: String, averageConfidence: Double, lineCount: Int) {
        self.pageNumber = pageNumber
        self.text = text
        self.averageConfidence = averageConfidence
        self.lineCount = lineCount
    }
}

public struct AttachmentStructuredOcrResult: Sendable, Equatable {
    public let status: AttachmentIndexStatus
    public let pages: [AttachmentOcrPageBlock]
    public let totalPageCount: Int
    public let scannedPageCount: Int
    public let combinedText: String
    public let preset: AttachmentOcrLanguagePreset

    public var averageConfidence: Double {
        let valid = pages.filter { !$0.text.isEmpty }
        guard !valid.isEmpty else { return 0 }
        return valid.map(\.averageConfidence).reduce(0, +) / Double(valid.count)
    }

    public init(
        status: AttachmentIndexStatus,
        pages: [AttachmentOcrPageBlock],
        totalPageCount: Int,
        scannedPageCount: Int,
        combinedText: String,
        preset: AttachmentOcrLanguagePreset
    ) {
        self.status = status
        self.pages = pages
        self.totalPageCount = totalPageCount
        self.scannedPageCount = scannedPageCount
        self.combinedText = combinedText
        self.preset = preset
    }
}

public enum AttachmentVisionOCR: Sendable {
    public struct Result: Sendable, Equatable {
        public let status: AttachmentIndexStatus
        public let text: String
        public let pageCount: Int?
        public let ocrPageCount: Int?

        public init(status: AttachmentIndexStatus, text: String, pageCount: Int?, ocrPageCount: Int? = nil) {
            self.status = status
            self.text = text
            self.pageCount = pageCount
            self.ocrPageCount = ocrPageCount
        }
    }

    public static let supportedImageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "webp", "bmp",
    ]

    public static let supportedImageMimeTypes: Set<String> = [
        "image/png", "image/jpeg", "image/jpg", "image/heic", "image/heif",
        "image/tiff", "image/x-tiff", "image/webp", "image/bmp", "image/x-ms-bmp",
    ]

    public static let recognitionLanguages: [String] = ["zh-Hans", "zh-Hant", "en-US"]

    public static func isImageSupported(filename: String, contentType: String) -> Bool {
        let ext = normalizedExtension(from: filename)
        if !ext.isEmpty { return supportedImageExtensions.contains(ext) }
        return supportedImageMimeTypes.contains(normalizedMimeType(from: contentType))
    }

    public static func isOcrCandidate(filename: String, contentType: String) -> Bool {
        if isImageSupported(filename: filename, contentType: contentType) { return true }
        if normalizedExtension(from: filename) == "pdf" { return true }
        let mime = normalizedMimeType(from: contentType)
        return mime == "application/pdf" || mime == "application/x-pdf"
    }

    public static func extractFromImage(
        data: Data,
        maxInputBytes: Int = AttachmentContentLimits.maxInputBytes,
        maxExtractedChars: Int = AttachmentContentLimits.maxExtractedChars,
        maxDimension: Int = AttachmentContentLimits.maxOcrImageDimension,
        minConfidence: Float = AttachmentContentLimits.minOcrConfidence
    ) -> Result {
        let structured = extractStructuredFromImage(
            data: data,
            preset: .cjkEnglish,
            maxInputBytes: maxInputBytes,
            maxExtractedChars: maxExtractedChars,
            maxDimension: maxDimension,
            minConfidence: minConfidence
        )
        return Result(
            status: structured.status,
            text: structured.combinedText,
            pageCount: nil,
            ocrPageCount: nil
        )
    }

    public static func extractStructuredFromImage(
        data: Data,
        preset: AttachmentOcrLanguagePreset = .autoMultilingual,
        maxInputBytes: Int = AttachmentContentLimits.maxInputBytes,
        maxExtractedChars: Int = AttachmentContentLimits.maxExtractedChars,
        maxDimension: Int = AttachmentContentLimits.maxOcrImageDimension,
        minConfidence: Float = AttachmentContentLimits.minOcrConfidence
    ) -> AttachmentStructuredOcrResult {
        guard data.count <= maxInputBytes else { return structuredEmpty(.skippedTooLarge, total: 1, scanned: 0, preset: preset) }
        guard !data.isEmpty else { return structuredEmpty(.noText, total: 1, scanned: 0, preset: preset) }
        guard let cgImage = decodeAndScaleCGImage(from: data, maxDimension: max(64, maxDimension)) else {
            return structuredEmpty(.failed, total: 1, scanned: 0, preset: preset)
        }
        switch recognizeText(in: cgImage, languages: preset.visionLanguages, minConfidence: minConfidence) {
        case .text(let recognized, let avgConfidence, let lineCount):
            let normalized = normalizeText(recognized, maxChars: maxExtractedChars)
            guard !normalized.isEmpty else { return structuredEmpty(.noText, total: 1, scanned: 1, preset: preset) }
            let block = AttachmentOcrPageBlock(pageNumber: 1, text: normalized, averageConfidence: avgConfidence, lineCount: lineCount)
            return AttachmentStructuredOcrResult(status: .indexed, pages: [block], totalPageCount: 1, scannedPageCount: 1, combinedText: normalized, preset: preset)
        case .empty:
            return structuredEmpty(.noText, total: 1, scanned: 1, preset: preset)
        case .failed:
            return structuredEmpty(.failed, total: 1, scanned: 0, preset: preset)
        }
    }

    public static func extractFromPDF(
        data: Data,
        maxInputBytes: Int = AttachmentContentLimits.maxInputBytes,
        maxPages: Int = AttachmentContentLimits.maxOcrPdfPages,
        maxExtractedChars: Int = AttachmentContentLimits.maxExtractedChars,
        maxDimension: Int = AttachmentContentLimits.maxOcrImageDimension,
        minConfidence: Float = AttachmentContentLimits.minOcrConfidence
    ) -> Result {
        let structured = extractStructuredFromPDF(
            data: data,
            preset: .cjkEnglish,
            maxInputBytes: maxInputBytes,
            maxPages: maxPages,
            maxExtractedChars: maxExtractedChars,
            maxDimension: maxDimension,
            minConfidence: minConfidence
        )
        return Result(
            status: structured.status,
            text: structured.combinedText,
            pageCount: structured.totalPageCount > 0 ? structured.totalPageCount : nil,
            ocrPageCount: structured.totalPageCount > 0 ? structured.scannedPageCount : nil
        )
    }

    public static func extractStructuredFromPDF(
        data: Data,
        preset: AttachmentOcrLanguagePreset = .autoMultilingual,
        maxInputBytes: Int = AttachmentContentLimits.maxInputBytes,
        maxPages: Int = AttachmentContentLimits.maxOcrPdfPages,
        maxExtractedChars: Int = AttachmentContentLimits.maxExtractedChars,
        maxDimension: Int = AttachmentContentLimits.maxOcrImageDimension,
        minConfidence: Float = AttachmentContentLimits.minOcrConfidence
    ) -> AttachmentStructuredOcrResult {
        guard data.count <= maxInputBytes else { return structuredEmpty(.skippedTooLarge, total: 0, scanned: 0, preset: preset) }
        guard !data.isEmpty else { return structuredEmpty(.noText, total: 0, scanned: 0, preset: preset) }
        guard let document = PDFDocument(data: data), document.pageCount > 0 else {
            return structuredEmpty(.failed, total: 0, scanned: 0, preset: preset)
        }

        let totalPages = document.pageCount
        let pagesToScan = min(totalPages, max(0, maxPages))
        guard pagesToScan > 0 else { return structuredEmpty(.noText, total: totalPages, scanned: 0, preset: preset) }

        var pageBlocks: [AttachmentOcrPageBlock] = []
        var chunks: [String] = []
        var totalChars = 0
        var scannedPages = 0
        var hadRecognitionFailure = false

        for pageIndex in 0..<pagesToScan {
            if Task.isCancelled {
                return structuredEmpty(.failed, pages: pageBlocks, total: totalPages, scanned: scannedPages, preset: preset)
            }
            guard let page = document.page(at: pageIndex),
                  let cgImage = renderPDFPage(page, maxDimension: max(64, maxDimension)) else {
                hadRecognitionFailure = true
                continue
            }
            scannedPages += 1
            switch recognizeText(in: cgImage, languages: preset.visionLanguages, minConfidence: minConfidence) {
            case .text(let pageText, let avgConfidence, let lineCount):
                let remaining = max(0, maxExtractedChars - totalChars)
                let cleaned = normalizeText(pageText, maxChars: remaining)
                guard !cleaned.isEmpty else { continue }
                pageBlocks.append(AttachmentOcrPageBlock(pageNumber: pageIndex + 1, text: cleaned, averageConfidence: avgConfidence, lineCount: lineCount))
                chunks.append(cleaned)
                totalChars += cleaned.count + 2
                if totalChars >= maxExtractedChars { break }
            case .empty:
                continue
            case .failed:
                hadRecognitionFailure = true
            }
            if totalChars >= maxExtractedChars { break }
        }

        if Task.isCancelled {
            return structuredEmpty(.failed, pages: pageBlocks, total: totalPages, scanned: scannedPages, preset: preset)
        }
        let combined = normalizeText(chunks.joined(separator: "\n\n"), maxChars: maxExtractedChars)
        if combined.isEmpty {
            let status: AttachmentIndexStatus = hadRecognitionFailure ? .failed : .noText
            return structuredEmpty(status, total: totalPages, scanned: scannedPages, preset: preset)
        }
        return AttachmentStructuredOcrResult(
            status: .indexed,
            pages: pageBlocks,
            totalPageCount: totalPages,
            scannedPageCount: scannedPages,
            combinedText: combined,
            preset: preset
        )
    }

    private static func structuredEmpty(
        _ status: AttachmentIndexStatus,
        pages: [AttachmentOcrPageBlock] = [],
        total: Int,
        scanned: Int,
        preset: AttachmentOcrLanguagePreset
    ) -> AttachmentStructuredOcrResult {
        AttachmentStructuredOcrResult(
            status: status,
            pages: pages,
            totalPageCount: total,
            scannedPageCount: scanned,
            combinedText: "",
            preset: preset
        )
    }

    // MARK: - Vision Recognition

    private enum RecognitionOutcome {
        case text(String, averageConfidence: Double, lineCount: Int)
        case empty
        case failed
    }

    private struct RecognizedFragment {
        let text: String
        let box: CGRect
    }

    private static func recognizeText(
        in cgImage: CGImage,
        languages: [String],
        minConfidence: Float
    ) -> RecognitionOutcome {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = languages.isEmpty ? recognitionLanguages : languages

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return .failed
        }

        guard let observations = request.results, !observations.isEmpty else {
            return .empty
        }

        var fragments: [RecognizedFragment] = []
        fragments.reserveCapacity(observations.count)
        var confidenceSum = 0.0

        for observation in observations {
            guard let candidate = observation.topCandidates(1).first else { continue }
            guard candidate.confidence >= minConfidence else { continue }
            let trimmed = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            fragments.append(RecognizedFragment(text: trimmed, box: observation.boundingBox))
            confidenceSum += Double(candidate.confidence)
        }

        guard !fragments.isEmpty else {
            return .empty
        }

        let (orderedText, lineCount) = assembleReadingOrder(fragments)
        guard !orderedText.isEmpty else { return .empty }
        let avgConfidence = confidenceSum / Double(fragments.count)
        return .text(orderedText, averageConfidence: avgConfidence, lineCount: lineCount)
    }

    private static func assembleReadingOrder(_ fragments: [RecognizedFragment]) -> (String, Int) {
        // Vision boundingBox uses normalized bottom-left origin; higher midY appears earlier on page.
        let sortedByY = fragments.sorted { lhs, rhs in
            if abs(lhs.box.midY - rhs.box.midY) > 0.002 {
                return lhs.box.midY > rhs.box.midY
            }
            return lhs.box.minX < rhs.box.minX
        }

        var rows: [[RecognizedFragment]] = []
        var rowAnchors: [(midY: CGFloat, height: CGFloat)] = []

        for fragment in sortedByY {
            if let lastIndex = rows.indices.last {
                let anchor = rowAnchors[lastIndex]
                let tolerance = max(0.008, min(fragment.box.height, anchor.height) * 0.55)
                if abs(fragment.box.midY - anchor.midY) <= tolerance {
                    rows[lastIndex].append(fragment)
                    continue
                }
            }
            rows.append([fragment])
            rowAnchors.append((midY: fragment.box.midY, height: fragment.box.height))
        }

        let lines: [String] = rows.compactMap { row in
            let line = row
                .sorted { $0.box.minX < $1.box.minX }
                .map(\.text)
                .joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return line.isEmpty ? nil : line
        }

        return (lines.joined(separator: "\n"), lines.count)
    }

    // MARK: - Image & PDF Rasterization

    private static func decodeAndScaleCGImage(from data: Data, maxDimension: Int) -> CGImage? {
        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary),
              CGImageSourceGetCount(source) > 0 else {
            return nil
        }

        var pixelWidth = 0
        var pixelHeight = 0
        var orientation = 1
        if let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            pixelWidth = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
            pixelHeight = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
            orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        }

        let longest = max(pixelWidth, pixelHeight)
        if longest > maxDimension || orientation != 1 {
            let targetMax = longest > 0 ? min(longest, maxDimension) : maxDimension
            let thumbOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: targetMax,
            ]
            if let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) {
                return thumbnail
            }
        }

        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCache: false] as CFDictionary)
    }

    private static func renderPDFPage(_ page: PDFPage, maxDimension: Int) -> CGImage? {
        var box = page.bounds(for: .mediaBox)
        var displayBox: PDFDisplayBox = .mediaBox
        if box.isEmpty || box.width <= 0 || box.height <= 0 {
            box = page.bounds(for: .cropBox)
            displayBox = .cropBox
        }
        guard !box.isEmpty, box.width > 0, box.height > 0 else {
            return nil
        }

        let rotation = ((page.rotation % 360) + 360) % 360
        let rotatedWidth = (rotation == 90 || rotation == 270) ? box.height : box.width
        let rotatedHeight = (rotation == 90 || rotation == 270) ? box.width : box.height
        let longest = max(rotatedWidth, rotatedHeight)
        guard longest > 0 else { return nil }

        let scale = min(2.0, CGFloat(maxDimension) / longest)
        let pixelWidth = max(1, Int((rotatedWidth * scale).rounded()))
        let pixelHeight = max(1, Int((rotatedHeight * scale).rounded()))

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: pixelWidth,
            height: pixelHeight,
            bitsPerComponent: 8,
            bytesPerRow: pixelWidth * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return nil
        }

        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        context.interpolationQuality = .high
        context.scaleBy(x: scale, y: scale)
        page.draw(with: displayBox, to: context)

        return context.makeImage()
    }

    // MARK: - Helpers

    static func normalizedExtension(from filename: String) -> String {
        let trimmed = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        return (trimmed as NSString).pathExtension.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func normalizedMimeType(from contentType: String) -> String {
        let base = contentType.split(separator: ";", maxSplits: 1).first.map(String.init) ?? contentType
        return base.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    static func normalizeText(_ raw: String, maxChars: Int) -> String {
        guard maxChars > 0 else { return "" }
        let unifiedNewlines = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        var lines: [String] = []
        var blankRun = 0
        for rawLine in unifiedNewlines.split(separator: "\n", omittingEmptySubsequences: false) {
            let collapsedSpaces = rawLine
                .split(whereSeparator: { $0 == " " || $0 == "\t" })
                .joined(separator: " ")
                .trimmingCharacters(in: .whitespaces)
            if collapsedSpaces.isEmpty {
                blankRun += 1
                if blankRun <= 1 && !lines.isEmpty {
                    lines.append("")
                }
            } else {
                blankRun = 0
                lines.append(collapsedSpaces)
            }
        }

        let joined = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        if joined.count <= maxChars {
            return joined
        }
        return String(joined.prefix(maxChars))
    }
}
