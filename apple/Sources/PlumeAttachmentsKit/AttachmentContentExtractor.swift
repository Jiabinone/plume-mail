import Foundation
import PlumeModels
import PDFKit

public enum AttachmentContentExtractor: Sendable {
    public struct ExtractionResult: Sendable, Equatable {
        public let status: AttachmentIndexStatus
        public let text: String
        public let pageCount: Int?
        public let extractionMethod: AttachmentExtractionMethod?
        public let ocrPageCount: Int?

        public init(
            status: AttachmentIndexStatus,
            text: String,
            pageCount: Int?,
            extractionMethod: AttachmentExtractionMethod? = nil,
            ocrPageCount: Int? = nil
        ) {
            self.status = status
            self.text = text
            self.pageCount = pageCount
            self.extractionMethod = extractionMethod
            self.ocrPageCount = ocrPageCount
        }
    }

    private static let pdfExtensions: Set<String> = ["pdf"]
    private static let htmlExtensions: Set<String> = ["html", "htm", "xhtml"]
    private static let rtfExtensions: Set<String> = ["rtf"]
    private static let plainTextExtensions: Set<String> = [
        "txt", "log", "md", "markdown", "csv", "tsv",
        "json", "yaml", "yml", "xml", "ics", "conf", "ini", "toml",
    ]

    private static let supportedExtensions: Set<String> =
        pdfExtensions
            .union(htmlExtensions)
            .union(rtfExtensions)
            .union(plainTextExtensions)

    private static let pdfMimeTypes: Set<String> = [
        "application/pdf",
        "application/x-pdf",
    ]

    private static let htmlMimeTypes: Set<String> = [
        "text/html",
        "application/xhtml+xml",
    ]

    private static let rtfMimeTypes: Set<String> = [
        "application/rtf",
        "text/rtf",
    ]

    private static let supportedStructuredMimeTypes: Set<String> = [
        "application/json",
        "application/xml",
        "application/x-yaml",
        "application/yaml",
        "application/csv",
        "application/javascript",
    ]

    public static func isSupported(filename: String, contentType: String) -> Bool {
        if AttachmentVisionOCR.isImageSupported(filename: filename, contentType: contentType) {
            return true
        }

        let ext = normalizedExtension(from: filename)
        let mime = normalizedMimeType(from: contentType)

        if !ext.isEmpty {
            return supportedExtensions.contains(ext)
        }

        if pdfMimeTypes.contains(mime) || htmlMimeTypes.contains(mime) || rtfMimeTypes.contains(mime) {
            return true
        }
        if supportedStructuredMimeTypes.contains(mime) {
            return true
        }
        return mime.hasPrefix("text/")
    }

    public static func extract(
        data: Data,
        filename: String,
        contentType: String,
        maxInputBytes: Int = AttachmentContentLimits.maxInputBytes,
        maxExtractedChars: Int = AttachmentContentLimits.maxExtractedChars,
        maxPdfPages: Int = AttachmentContentLimits.maxPdfPages,
        enableVisionOCR: Bool = true
    ) -> ExtractionResult {
        guard data.count <= maxInputBytes else {
            return ExtractionResult(status: .skippedTooLarge, text: "", pageCount: nil)
        }
        guard isSupported(filename: filename, contentType: contentType) else {
            return ExtractionResult(status: .skippedUnsupported, text: "", pageCount: nil)
        }
        guard !data.isEmpty else {
            return ExtractionResult(status: .noText, text: "", pageCount: nil)
        }

        if AttachmentVisionOCR.isImageSupported(filename: filename, contentType: contentType) {
            guard enableVisionOCR else {
                return ExtractionResult(status: .skippedUnsupported, text: "", pageCount: nil)
            }
            let ocr = AttachmentVisionOCR.extractFromImage(
                data: data,
                maxInputBytes: maxInputBytes,
                maxExtractedChars: maxExtractedChars
            )
            return ExtractionResult(
                status: ocr.status,
                text: ocr.text,
                pageCount: ocr.pageCount,
                extractionMethod: ocr.status == .indexed ? .visionOCR : nil,
                ocrPageCount: ocr.ocrPageCount
            )
        }

        let ext = normalizedExtension(from: filename)
        let mime = normalizedMimeType(from: contentType)

        if pdfExtensions.contains(ext) || (ext.isEmpty && pdfMimeTypes.contains(mime)) {
            return extractPDF(
                data: data,
                maxInputBytes: maxInputBytes,
                maxExtractedChars: maxExtractedChars,
                maxPdfPages: maxPdfPages,
                enableVisionOCR: enableVisionOCR
            )
        }

        if htmlExtensions.contains(ext) || (ext.isEmpty && htmlMimeTypes.contains(mime)) {
            guard let raw = decodeTextData(data) else {
                return ExtractionResult(status: .failed, text: "", pageCount: nil)
            }
            let stripped = stripHTML(raw)
            let normalized = normalizeText(stripped, maxChars: maxExtractedChars)
            return ExtractionResult(
                status: normalized.isEmpty ? .noText : .indexed,
                text: normalized,
                pageCount: nil,
                extractionMethod: normalized.isEmpty ? nil : .nativeText
            )
        }

        if rtfExtensions.contains(ext) || (ext.isEmpty && rtfMimeTypes.contains(mime)) {
            guard let raw = decodeTextData(data) else {
                return ExtractionResult(status: .failed, text: "", pageCount: nil)
            }
            let stripped = stripRTF(raw)
            let normalized = normalizeText(stripped, maxChars: maxExtractedChars)
            return ExtractionResult(
                status: normalized.isEmpty ? .noText : .indexed,
                text: normalized,
                pageCount: nil,
                extractionMethod: normalized.isEmpty ? nil : .nativeText
            )
        }

        guard let raw = decodeTextData(data) else {
            return ExtractionResult(status: .failed, text: "", pageCount: nil)
        }
        let normalized = normalizeText(raw, maxChars: maxExtractedChars)
        return ExtractionResult(
            status: normalized.isEmpty ? .noText : .indexed,
            text: normalized,
            pageCount: nil,
            extractionMethod: normalized.isEmpty ? nil : .nativeText
        )
    }

    // MARK: - PDF Extraction

    private static func extractPDF(
        data: Data,
        maxInputBytes: Int,
        maxExtractedChars: Int,
        maxPdfPages: Int,
        enableVisionOCR: Bool
    ) -> ExtractionResult {
        guard let document = PDFDocument(data: data), document.pageCount > 0 else {
            return ExtractionResult(status: .failed, text: "", pageCount: nil)
        }

        let totalPages = document.pageCount
        let pagesToScan = min(totalPages, max(0, maxPdfPages))
        var chunks: [String] = []
        var totalChars = 0

        for pageIndex in 0..<pagesToScan {
            guard let pageText = document.page(at: pageIndex)?.string else { continue }
            let cleanedPage = normalizeText(pageText, maxChars: max(0, maxExtractedChars - totalChars))
            guard !cleanedPage.isEmpty else { continue }
            chunks.append(cleanedPage)
            totalChars += cleanedPage.count + 2
            if totalChars >= maxExtractedChars {
                break
            }
        }

        let combined = normalizeText(chunks.joined(separator: "\n\n"), maxChars: maxExtractedChars)
        let nonWhitespaceCount = combined.unicodeScalars.reduce(into: 0) { count, scalar in
            if !CharacterSet.whitespacesAndNewlines.contains(scalar) {
                count += 1
            }
        }

        if nonWhitespaceCount >= AttachmentContentLimits.minNativePdfCharsBeforeOcrFallback {
            return ExtractionResult(
                status: .indexed,
                text: combined,
                pageCount: totalPages,
                extractionMethod: .nativeText
            )
        }

        if enableVisionOCR {
            let ocr = AttachmentVisionOCR.extractFromPDF(
                data: data,
                maxInputBytes: maxInputBytes,
                maxPages: min(max(0, maxPdfPages), AttachmentContentLimits.maxOcrPdfPages),
                maxExtractedChars: maxExtractedChars
            )
            if ocr.status == .indexed {
                return ExtractionResult(
                    status: .indexed,
                    text: ocr.text,
                    pageCount: ocr.pageCount ?? totalPages,
                    extractionMethod: .visionOCR,
                    ocrPageCount: ocr.ocrPageCount
                )
            }
            if !combined.isEmpty {
                return ExtractionResult(
                    status: .indexed,
                    text: combined,
                    pageCount: totalPages,
                    extractionMethod: .nativeText
                )
            }
            return ExtractionResult(
                status: ocr.status,
                text: "",
                pageCount: ocr.pageCount ?? totalPages,
                extractionMethod: nil,
                ocrPageCount: ocr.ocrPageCount
            )
        }

        if !combined.isEmpty {
            return ExtractionResult(
                status: .indexed,
                text: combined,
                pageCount: totalPages,
                extractionMethod: .nativeText
            )
        }
        return ExtractionResult(status: .noText, text: "", pageCount: totalPages)
    }

    // MARK: - Text, HTML & RTF Helpers

    private static func normalizedExtension(from filename: String) -> String {
        AttachmentVisionOCR.normalizedExtension(from: filename)
    }

    private static func normalizedMimeType(from contentType: String) -> String {
        AttachmentVisionOCR.normalizedMimeType(from: contentType)
    }

    private static func decodeTextData(_ data: Data) -> String? {
        if data.count >= 2 {
            let b0 = data[data.startIndex]
            let b1 = data[data.index(after: data.startIndex)]
            if (b0 == 0xFF && b1 == 0xFE) || (b0 == 0xFE && b1 == 0xFF) {
                return String(data: data, encoding: .utf16)
            }
        }
        if data.contains(0) {
            return nil
        }
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        return String(data: data, encoding: .isoLatin1)
    }

    private static func stripHTML(_ html: String) -> String {
        var result = html
        let patterns: [(String, String)] = [
            ("(?is)<script\\b[^>]*>.*?</script>", " "),
            ("(?is)<style\\b[^>]*>.*?</style>", " "),
            ("(?is)<!--.*?-->", " "),
            ("(?i)<br\\s*/?>", "\n"),
            ("(?i)</(p|div|li|tr|h[1-6]|section|article|blockquote)>", "\n"),
            ("<[^>]+>", " "),
        ]
        for (pattern, replacement) in patterns {
            result = result.replacingOccurrences(
                of: pattern,
                with: replacement,
                options: .regularExpression
            )
        }
        return decodeHTMLEntities(result)
    }

    private static func decodeHTMLEntities(_ text: String) -> String {
        var decoded = text
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")

        guard decoded.contains("&#"),
              let regex = try? NSRegularExpression(pattern: "&#(x?[0-9A-Fa-f]+);") else {
            return decoded
        }
        let matches = regex.matches(in: decoded, range: NSRange(decoded.startIndex..<decoded.endIndex, in: decoded))
        for match in matches.reversed() {
            guard match.numberOfRanges >= 2,
                  let fullRange = Range(match.range(at: 0), in: decoded),
                  let codeRange = Range(match.range(at: 1), in: decoded) else {
                continue
            }
            let token = String(decoded[codeRange])
            let scalarValue: UInt32?
            if token.lowercased().hasPrefix("x") {
                scalarValue = UInt32(token.dropFirst(), radix: 16)
            } else {
                scalarValue = UInt32(token, radix: 10)
            }
            if let scalarValue, let scalar = UnicodeScalar(scalarValue) {
                decoded.replaceSubrange(fullRange, with: String(Character(scalar)))
            }
        }
        return decoded
    }

    private static func stripRTF(_ rtf: String) -> String {
        guard rtf.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("{\\rtf") else {
            return rtf
        }
        let ignoredDestinations: Set<String> = [
            "fonttbl", "colortbl", "stylesheet", "info", "pict", "object",
            "header", "footer", "headerl", "headerr", "headerf", "footerl",
            "footerr", "footerf", "footnote", "fldinst",
        ]
        var output = ""
        var groupIgnorableStack: [Bool] = []
        var index = rtf.startIndex

        while index < rtf.endIndex {
            let ch = rtf[index]
            let isIgnoring = groupIgnorableStack.last ?? false

            if ch == "{" {
                groupIgnorableStack.append(isIgnoring)
                index = rtf.index(after: index)
            } else if ch == "}" {
                if !groupIgnorableStack.isEmpty {
                    groupIgnorableStack.removeLast()
                }
                index = rtf.index(after: index)
            } else if ch == "\\" {
                let nextIndex = rtf.index(after: index)
                guard nextIndex < rtf.endIndex else { break }
                let escaped = rtf[nextIndex]

                if escaped == "\\" || escaped == "{" || escaped == "}" {
                    if !isIgnoring { output.append(escaped) }
                    index = rtf.index(after: nextIndex)
                } else if escaped == "*" {
                    if !groupIgnorableStack.isEmpty {
                        groupIgnorableStack[groupIgnorableStack.count - 1] = true
                    }
                    index = rtf.index(after: nextIndex)
                } else if escaped == "~" {
                    if !isIgnoring { output.append(" ") }
                    index = rtf.index(after: nextIndex)
                } else if escaped == "'" {
                    let hexStart = rtf.index(after: nextIndex)
                    if let hexEnd = rtf.index(hexStart, offsetBy: 2, limitedBy: rtf.endIndex),
                       let byte = UInt8(rtf[hexStart..<hexEnd], radix: 16),
                       let scalar = UnicodeScalar(Int(byte)) {
                        if !isIgnoring { output.append(Character(scalar)) }
                        index = hexEnd
                    } else {
                        index = hexStart
                    }
                } else if escaped.isLetter {
                    var wordEnd = nextIndex
                    while wordEnd < rtf.endIndex && rtf[wordEnd].isLetter {
                        wordEnd = rtf.index(after: wordEnd)
                    }
                    let word = String(rtf[nextIndex..<wordEnd])
                    var paramEnd = wordEnd
                    if paramEnd < rtf.endIndex && (rtf[paramEnd] == "-" || rtf[paramEnd].isNumber) {
                        paramEnd = rtf.index(after: paramEnd)
                        while paramEnd < rtf.endIndex && rtf[paramEnd].isNumber {
                            paramEnd = rtf.index(after: paramEnd)
                        }
                    }
                    let paramStr = String(rtf[wordEnd..<paramEnd])
                    if paramEnd < rtf.endIndex && rtf[paramEnd] == " " {
                        paramEnd = rtf.index(after: paramEnd)
                    }

                    if ignoredDestinations.contains(word), !groupIgnorableStack.isEmpty {
                        groupIgnorableStack[groupIgnorableStack.count - 1] = true
                    } else if !isIgnoring {
                        if word == "par" || word == "line" {
                            output.append("\n")
                        } else if word == "tab" {
                            output.append("\t")
                        } else if word == "u", let code = Int32(paramStr) {
                            let unsigned = code < 0 ? UInt32(bitPattern: Int32(Int(code) + 65536)) : UInt32(code)
                            if let scalar = UnicodeScalar(unsigned) {
                                output.append(Character(scalar))
                            }
                        }
                    }
                    index = paramEnd
                } else {
                    index = rtf.index(after: nextIndex)
                }
            } else {
                if !isIgnoring && ch != "\r" && ch != "\n" {
                    output.append(ch)
                }
                index = rtf.index(after: index)
            }
        }
        return output
    }

    private static func normalizeText(_ raw: String, maxChars: Int) -> String {
        AttachmentVisionOCR.normalizeText(raw, maxChars: maxChars)
    }
}
