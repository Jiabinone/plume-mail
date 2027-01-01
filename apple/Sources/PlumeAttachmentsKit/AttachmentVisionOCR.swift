import CoreGraphics
import Foundation
import PlumeModels
import ImageIO
import PDFKit
import Vision

public enum AttachmentVisionOCR: Sendable {
    public struct Result: Sendable, Equatable {
        public let status: AttachmentIndexStatus
        public let text: String
        public let pageCount: Int?
        public let ocrPageCount: Int?

        public init(
            status: AttachmentIndexStatus,
            text: String,
            pageCount: Int?,
            ocrPageCount: Int? = nil
        ) {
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
        "image/png",
        "image/jpeg",
        "image/jpg",
        "image/heic",
        "image/heif",
        "image/tiff",
        "image/x-tiff",
        "image/webp",
        "image/bmp",
        "image/x-ms-bmp",
    ]

    public static let recognitionLanguages: [String] = ["zh-Hans", "zh-Hant", "en-US"]

    public static func isImageSupported(filename: String, contentType: String) -> Bool {
        let ext = normalizedExtension(from: filename)
        if !ext.isEmpty {
            return supportedImageExtensions.contains(ext)
        }
        let mime = normalizedMimeType(from: contentType)
        return supportedImageMimeTypes.contains(mime)
    }

    public static func extractFromImage(
        data: Data,
        maxInputBytes: Int = AttachmentContentLimits.maxInputBytes,
        maxExtractedChars: Int = AttachmentContentLimits.maxExtractedChars,
        maxDimension: Int = AttachmentContentLimits.maxOcrImageDimension,
        minConfidence: Float = AttachmentContentLimits.minOcrConfidence
    ) -> Result {
        guard data.count <= maxInputBytes else {
            return Result(status: .skippedTooLarge, text: "", pageCount: nil, ocrPageCount: nil)
        }
        guard !data.isEmpty else {
            return Result(status: .noText, text: "", pageCount: nil, ocrPageCount: nil)
        }
        guard let cgImage = decodeAndScaleCGImage(from: data, maxDimension: max(64, maxDimension)) else {
            return Result(status: .failed, text: "", pageCount: nil, ocrPageCount: nil)
        }

        switch recognizeText(in: cgImage, minConfidence: minConfidence) {
        case .text(let recognized):
            let normalized = normalizeText(recognized, maxChars: maxExtractedChars)
            if normalized.isEmpty {
                return Result(status: .noText, text: "", pageCount: nil, ocrPageCount: nil)
            }
            return Result(status: .indexed, text: normalized, pageCount: nil, ocrPageCount: nil)
        case .empty:
            return Result(status: .noText, text: "", pageCount: nil, ocrPageCount: nil)
        case .failed:
            return Result(status: .failed, text: "", pageCount: nil, ocrPageCount: nil)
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
        guard data.count <= maxInputBytes else {
            return Result(status: .skippedTooLarge, text: "", pageCount: nil, ocrPageCount: nil)
        }
        guard !data.isEmpty else {
            return Result(status: .noText, text: "", pageCount: nil, ocrPageCount: nil)
        }
        guard let document = PDFDocument(data: data), document.pageCount > 0 else {
            return Result(status: .failed, text: "", pageCount: nil, ocrPageCount: nil)
        }

        let totalPages = document.pageCount
        let pagesToScan = min(totalPages, max(0, maxPages))
        guard pagesToScan > 0 else {
            return Result(status: .noText, text: "", pageCount: totalPages, ocrPageCount: 0)
        }

        var chunks: [String] = []
        var totalChars = 0
        var scannedPages = 0
        var hadRecognitionFailure = false

        for pageIndex in 0..<pagesToScan {
            if Task.isCancelled {
                return Result(status: .failed, text: "", pageCount: totalPages, ocrPageCount: scannedPages)
            }
            guard let page = document.page(at: pageIndex),
                  let cgImage = renderPDFPage(page, maxDimension: max(64, maxDimension)) else {
                hadRecognitionFailure = true
                continue
            }

            scannedPages += 1
            switch recognizeText(in: cgImage, minConfidence: minConfidence) {
            case .text(let pageText):
                let remaining = max(0, maxExtractedChars - totalChars)
                let cleaned = normalizeText(pageText, maxChars: remaining)
                guard !cleaned.isEmpty else { continue }
                chunks.append(cleaned)
                totalChars += cleaned.count + 2
                if totalChars >= maxExtractedChars {
                    break
                }
            case .empty:
                continue
            case .failed:
                hadRecognitionFailure = true
            }

            if totalChars >= maxExtractedChars {
                break
            }
        }

        if Task.isCancelled {
            return Result(status: .failed, text: "", pageCount: totalPages, ocrPageCount: scannedPages)
        }

        let combined = normalizeText(chunks.joined(separator: "\n\n"), maxChars: maxExtractedChars)
        if combined.isEmpty {
            let status: AttachmentIndexStatus = (hadRecognitionFailure && scannedPages == 0) || hadRecognitionFailure
                ? .failed
                : .noText
            return Result(status: status, text: "", pageCount: totalPages, ocrPageCount: scannedPages)
        }
        return Result(
            status: .indexed,
            text: combined,
            pageCount: totalPages,
            ocrPageCount: scannedPages
        )
    }

    // MARK: - Vision Recognition

    private enum RecognitionOutcome {
        case text(String)
        case empty
        case failed
    }

    private struct RecognizedFragment {
        let text: String
        let box: CGRect
    }

    private static func recognizeText(in cgImage: CGImage, minConfidence: Float) -> RecognitionOutcome {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = recognitionLanguages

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

        for observation in observations {
            guard let candidate = observation.topCandidates(1).first else { continue }
            guard candidate.confidence >= minConfidence else { continue }
            let trimmed = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            fragments.append(RecognizedFragment(text: trimmed, box: observation.boundingBox))
        }

        guard !fragments.isEmpty else {
            return .empty
        }

        let orderedText = assembleReadingOrder(fragments)
        return orderedText.isEmpty ? .empty : .text(orderedText)
    }

    private static func assembleReadingOrder(_ fragments: [RecognizedFragment]) -> String {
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

        return lines.joined(separator: "\n")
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
