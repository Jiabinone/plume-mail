import CoreGraphics
import CoreText
import Foundation
import PlumeModels
import ImageIO
import PDFKit
import UniformTypeIdentifiers

/// Pure Apple `PDFKit` / `CoreGraphics` / `CoreText` / `ImageIO` engine for rendering
/// crisp vector PDF watermarks, raster image watermarks, live thumbnails, and demo PDFs.
public enum ComposeWatermarkEngine: Sendable {
    private static let cachedDemoPdfData: Data = buildDemoConfidentialPDF()

    // MARK: - Unified Dispatch

    /// Applies a watermark to either a PDF or supported raster image attachment.
    public static func apply(
        data: Data,
        filename: String,
        contentType: String,
        options: WatermarkOptions = WatermarkOptions(),
        recipientHint: String? = nil,
        date: Date = Date(),
        localeCode: String = "en"
    ) -> WatermarkResult? {
        let attachment = ComposeAttachment(
            filename: filename,
            contentType: contentType,
            sizeBytes: data.count
        )
        if ComposeWatermarkHelper.isPDFAttachment(attachment) {
            return applyToPDF(
                data: data,
                filename: filename,
                options: options,
                recipientHint: recipientHint,
                date: date,
                localeCode: localeCode
            )
        }
        if ComposeWatermarkHelper.isImageAttachment(attachment) {
            return applyToImage(
                data: data,
                filename: filename,
                contentType: contentType,
                options: options,
                recipientHint: recipientHint,
                date: date,
                localeCode: localeCode
            )
        }
        return nil
    }

    // MARK: - Vector PDF Watermarking

    /// Renders pure-vector watermarks across every page of a PDF document while respecting
    /// each page's `mediaBox` dimensions and `rotation` (0/90/180/270).
    public static func applyToPDF(
        data: Data,
        filename: String = "document.pdf",
        options: WatermarkOptions = WatermarkOptions(),
        recipientHint: String? = nil,
        date: Date = Date(),
        localeCode: String = "en"
    ) -> WatermarkResult? {
        guard !data.isEmpty,
              let pdfDoc = PDFDocument(data: data),
              pdfDoc.pageCount > 0 else {
            return nil
        }

        let renderedText = ComposeWatermarkHelper.resolveText(
            options: options,
            recipientHint: recipientHint,
            date: date,
            localeCode: localeCode
        )

        let outData = NSMutableData()
        guard let consumer = CGDataConsumer(data: outData as CFMutableData),
              let pdfContext = CGContext(consumer: consumer, mediaBox: nil, nil) else {
            return nil
        }

        var renderedPages = 0
        for pageIndex in 0..<pdfDoc.pageCount {
            guard let page = pdfDoc.page(at: pageIndex) else { continue }
            let rawMediaBox = page.bounds(for: .mediaBox)
            let rotation = ((page.rotation % 360) + 360) % 360
            let swapsAxes = rotation == 90 || rotation == 270
            let visualWidth = max(1, swapsAxes ? rawMediaBox.height : rawMediaBox.width)
            let visualHeight = max(1, swapsAxes ? rawMediaBox.width : rawMediaBox.height)
            var outputBox = CGRect(x: 0, y: 0, width: visualWidth, height: visualHeight)

            let pageInfo: [CFString: Any] = [
                kCGPDFContextMediaBox: Data(bytes: &outputBox, count: MemoryLayout<CGRect>.size)
            ]
            pdfContext.beginPDFPage(pageInfo as CFDictionary)
            pdfContext.saveGState()

            if let cgPage = page.pageRef {
                let transform = cgPage.getDrawingTransform(
                    .mediaBox,
                    rect: outputBox,
                    rotate: 0,
                    preserveAspectRatio: true
                )
                pdfContext.concatenate(transform)
                pdfContext.drawPDFPage(cgPage)
            } else {
                page.draw(with: .mediaBox, to: pdfContext)
            }

            pdfContext.restoreGState()

            drawWatermark(
                in: outputBox,
                context: pdfContext,
                text: renderedText,
                options: options
            )

            pdfContext.endPDFPage()
            renderedPages += 1
        }

        pdfContext.closePDF()

        let resultData = outData as Data
        guard renderedPages > 0, !resultData.isEmpty else {
            return nil
        }

        let outFilename = ComposeWatermarkHelper.watermarkedFilename(
            from: filename,
            contentType: "application/pdf"
        )
        return WatermarkResult(
            data: resultData,
            filename: outFilename,
            contentType: "application/pdf",
            pageCount: renderedPages,
            byteSize: resultData.count,
            renderedText: renderedText
        )
    }

    // MARK: - Raster Image Watermarking

    /// Decodes a supported raster image (with EXIF orientation baked in), composites the
    /// confidential watermark, and encodes cleanly via `ImageIO`.
    public static func applyToImage(
        data: Data,
        filename: String,
        contentType: String,
        options: WatermarkOptions = WatermarkOptions(),
        recipientHint: String? = nil,
        date: Date = Date(),
        localeCode: String = "en"
    ) -> WatermarkResult? {
        guard !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let typeIdentifier = CGImageSourceGetType(source) as String?,
              isSupportedRasterImageType(identifier: typeIdentifier, filename: filename),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return nil
        }

        let rawWidth = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let rawHeight = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        guard rawWidth > 0, rawHeight > 0 else { return nil }

        let tiffDict = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let rawOrientation = (props[kCGImagePropertyOrientation] as? NSNumber)?.intValue
            ?? (tiffDict?[kCGImagePropertyTIFFOrientation] as? NSNumber)?.intValue
            ?? 1
        let swapsAxes = (5...8).contains(rawOrientation)
        let visualWidth = swapsAxes ? rawHeight : rawWidth
        let visualHeight = swapsAxes ? rawWidth : rawHeight
        let maxEdge = max(1, max(visualWidth, visualHeight))

        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxEdge,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary)
                ?? CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }

        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0 else { return nil }

        let sourceHasAlpha: Bool = {
            let alpha = cgImage.alphaInfo
            return alpha == .first || alpha == .last || alpha == .premultipliedFirst || alpha == .premultipliedLast
        }()
        let isPngSource = typeIdentifier == UTType.png.identifier

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = (isPngSource || sourceHasAlpha)
            ? CGImageAlphaInfo.premultipliedLast.rawValue
            : CGImageAlphaInfo.noneSkipLast.rawValue
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return nil
        }

        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.draw(cgImage, in: bounds)

        let renderedText = ComposeWatermarkHelper.resolveText(
            options: options,
            recipientHint: recipientHint,
            date: date,
            localeCode: localeCode
        )
        drawWatermark(in: bounds, context: context, text: renderedText, options: options)

        guard let outputImage = context.makeImage() else {
            return nil
        }

        let (destType, outFilename, outContentType) = resolveOutputFormat(
            sourceFormatIdentifier: typeIdentifier,
            filename: filename,
            contentType: contentType,
            preserveAlpha: isPngSource || sourceHasAlpha
        )

        let outData = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            outData as CFMutableData,
            destType.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }

        var destProps: [CFString: Any] = [
            kCGImagePropertyOrientation: 1,
        ]
        if destType != .png {
            destProps[kCGImageDestinationLossyCompressionQuality] = 0.90
        }
        CGImageDestinationAddImage(destination, outputImage, destProps as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }

        let resultData = outData as Data
        guard !resultData.isEmpty else { return nil }

        return WatermarkResult(
            data: resultData,
            filename: outFilename,
            contentType: outContentType,
            pageCount: 1,
            byteSize: resultData.count,
            renderedText: renderedText
        )
    }

    // MARK: - Live Preview Thumbnail

    /// Generates a lightweight <= 360px preview `CGImage` for real-time popover controls.
    public static func renderPreviewImage(
        sourceData: Data,
        isPDF: Bool,
        options: WatermarkOptions,
        recipientHint: String? = nil,
        date: Date = Date(),
        localeCode: String = "en",
        maxEdge: Int = 360
    ) -> CGImage? {
        guard !sourceData.isEmpty, maxEdge >= 48 else { return nil }
        let clampedEdge = min(720, maxEdge)
        let renderedText = ComposeWatermarkHelper.resolveText(
            options: options,
            recipientHint: recipientHint,
            date: date,
            localeCode: localeCode
        )

        if isPDF {
            guard let pdfDoc = PDFDocument(data: sourceData),
                  let page = pdfDoc.page(at: 0) else {
                return nil
            }
            let rawBox = page.bounds(for: .mediaBox)
            let rotation = ((page.rotation % 360) + 360) % 360
            let swapsAxes = rotation == 90 || rotation == 270
            let visualW = max(1.0, swapsAxes ? rawBox.height : rawBox.width)
            let visualH = max(1.0, swapsAxes ? rawBox.width : rawBox.height)
            let scale = CGFloat(clampedEdge) / max(visualW, visualH)
            let pxW = max(1, Int((visualW * scale).rounded()))
            let pxH = max(1, Int((visualH * scale).rounded()))

            let colorSpace = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: nil,
                width: pxW,
                height: pxH,
                bitsPerComponent: 8,
                bytesPerRow: pxW * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else {
                return nil
            }

            let targetRect = CGRect(x: 0, y: 0, width: pxW, height: pxH)
            ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            ctx.fill(targetRect)

            ctx.saveGState()
            if let cgPage = page.pageRef {
                let transform = cgPage.getDrawingTransform(
                    .mediaBox,
                    rect: targetRect,
                    rotate: 0,
                    preserveAspectRatio: true
                )
                ctx.concatenate(transform)
                ctx.drawPDFPage(cgPage)
            } else {
                ctx.scaleBy(x: scale, y: scale)
                page.draw(with: .mediaBox, to: ctx)
            }
            ctx.restoreGState()

            drawWatermark(in: targetRect, context: ctx, text: renderedText, options: options)
            return ctx.makeImage()
        } else {
            guard let source = CGImageSourceCreateWithData(sourceData as CFData, nil),
                  CGImageSourceGetCount(source) > 0 else {
                return nil
            }
            let thumbOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: clampedEdge,
            ]
            guard let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
                return nil
            }
            let pxW = max(1, thumb.width)
            let pxH = max(1, thumb.height)
            let colorSpace = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: nil,
                width: pxW,
                height: pxH,
                bitsPerComponent: 8,
                bytesPerRow: pxW * 4,
                space: colorSpace,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else {
                return nil
            }
            let targetRect = CGRect(x: 0, y: 0, width: pxW, height: pxH)
            ctx.draw(thumb, in: targetRect)
            drawWatermark(in: targetRect, context: ctx, text: renderedText, options: options)
            return ctx.makeImage()
        }
    }

    // MARK: - Demo Confidential PDF Generator

    /// Deterministically generates a crisp 2-page vector "Series A Term Sheet" PDF for `--demo` and tests.
    public static func makeDemoConfidentialPDF() -> Data {
        cachedDemoPdfData
    }

    private static func buildDemoConfidentialPDF() -> Data {
        let pageRect = CGRect(x: 0, y: 0, width: 612, height: 792)
        let outData = NSMutableData()
        guard let consumer = CGDataConsumer(data: outData as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: nil, nil) else {
            return Data()
        }

        var box = pageRect
        let boxData = Data(bytes: &box, count: MemoryLayout<CGRect>.size)

        // Page 1
        ctx.beginPDFPage([kCGPDFContextMediaBox: boxData] as CFDictionary)
        drawDemoPageChrome(
            in: pageRect,
            ctx: ctx,
            eyebrow: "PLUME VENTURES · TERM SHEET",
            title: "Series A Preferred Stock Financing",
            subtitle: "Strictly Private & Confidential — Prepared for Board Review",
            sections: [
                ("1. Investment & Valuation", "Pre-money valuation of USD $42,000,000 with an aggregate Series A round size of USD $10,500,000."),
                ("2. Security & Liquidation", "Series A Preferred Stock carrying 1.0x non-participating liquidation preference senior to Common Stock."),
                ("3. Protective Provisions", "Customary Series A consent rights for charter amendments, senior issuances, and M&A transactions."),
                ("4. Information Rights", "Quarterly unaudited financials within 30 days and annual audited statements within 90 days."),
            ],
            pageLabel: "Page 1 of 2"
        )
        ctx.endPDFPage()

        // Page 2
        ctx.beginPDFPage([kCGPDFContextMediaBox: boxData] as CFDictionary)
        drawDemoPageChrome(
            in: pageRect,
            ctx: ctx,
            eyebrow: "PLUME VENTURES · TERM SHEET",
            title: "Governance, Exclusivity & Confidentiality",
            subtitle: "Schedule B — Binding Confidentiality & No-Shop Covenants",
            sections: [
                ("5. Board Composition", "Five-member Board: two Founder seats, two Series A Investor seats, and one mutually agreed independent."),
                ("6. Employee Option Pool", "Unallocated post-closing option pool equal to 12.5% of fully diluted capitalization."),
                ("7. Confidentiality", "Neither the Company nor Investors shall disclose the existence or terms hereof without prior written consent."),
                ("8. Exclusivity Window", "Thirty (30) calendar days from execution for confirmatory legal, IP, and financial diligence."),
            ],
            pageLabel: "Page 2 of 2"
        )
        ctx.endPDFPage()

        ctx.closePDF()
        return outData as Data
    }

    private static func drawDemoPageChrome(
        in rect: CGRect,
        ctx: CGContext,
        eyebrow: String,
        title: String,
        subtitle: String,
        sections: [(String, String)],
        pageLabel: String
    ) {
        ctx.saveGState()
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(rect)

        // Subtle header accent bar
        ctx.setFillColor(CGColor(red: 0.17, green: 0.31, blue: 0.68, alpha: 1))
        ctx.fill(CGRect(x: 52, y: rect.height - 64, width: 42, height: 3))

        drawDemoText(
            eyebrow,
            at: CGPoint(x: 52, y: rect.height - 92),
            fontSize: 10,
            bold: true,
            color: CGColor(red: 0.17, green: 0.31, blue: 0.68, alpha: 1),
            ctx: ctx
        )
        drawDemoText(
            title,
            at: CGPoint(x: 52, y: rect.height - 124),
            fontSize: 21,
            bold: true,
            color: CGColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 1),
            ctx: ctx
        )
        drawDemoText(
            subtitle,
            at: CGPoint(x: 52, y: rect.height - 148),
            fontSize: 11.5,
            bold: false,
            color: CGColor(red: 0.40, green: 0.44, blue: 0.52, alpha: 1),
            ctx: ctx
        )

        ctx.setStrokeColor(CGColor(red: 0.86, green: 0.88, blue: 0.92, alpha: 1))
        ctx.setLineWidth(1)
        ctx.move(to: CGPoint(x: 52, y: rect.height - 170))
        ctx.addLine(to: CGPoint(x: rect.width - 52, y: rect.height - 170))
        ctx.strokePath()

        var cursorY = rect.height - 210
        for (heading, body) in sections {
            drawDemoText(
                heading,
                at: CGPoint(x: 52, y: cursorY),
                fontSize: 13,
                bold: true,
                color: CGColor(red: 0.12, green: 0.15, blue: 0.21, alpha: 1),
                ctx: ctx
            )
            cursorY -= 20
            drawDemoText(
                body,
                at: CGPoint(x: 52, y: cursorY),
                fontSize: 10.5,
                bold: false,
                color: CGColor(red: 0.28, green: 0.31, blue: 0.38, alpha: 1),
                ctx: ctx
            )
            cursorY -= 58
        }

        drawDemoText(
            pageLabel,
            at: CGPoint(x: rect.width - 110, y: 42),
            fontSize: 9.5,
            bold: false,
            color: CGColor(red: 0.50, green: 0.54, blue: 0.60, alpha: 1),
            ctx: ctx
        )
        ctx.restoreGState()
    }

    private static func drawDemoText(
        _ string: String,
        at origin: CGPoint,
        fontSize: CGFloat,
        bold: Bool,
        color: CGColor,
        ctx: CGContext
    ) {
        let fontName = (bold ? "HelveticaNeue-Bold" : "HelveticaNeue") as CFString
        let font = CTFontCreateWithName(fontName, fontSize, nil)
        let attrs: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: color,
        ]
        guard let attrStr = CFAttributedStringCreate(nil, string as CFString, attrs as CFDictionary) else {
            return
        }
        let line = CTLineCreateWithAttributedString(attrStr)
        ctx.textMatrix = .identity
        ctx.textPosition = origin
        CTLineDraw(line, ctx)
    }

    // MARK: - Core Watermark Renderer

    private static func drawWatermark(
        in rect: CGRect,
        context: CGContext,
        text: String,
        options: WatermarkOptions
    ) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, rect.width > 8, rect.height > 8 else { return }

        let opacity = CGFloat(WatermarkOptions.clampedOpacity(options.opacity))
        let scale = CGFloat(WatermarkOptions.clampedFontScale(options.fontScale))
        let angle = CGFloat(WatermarkOptions.clampedAngle(options.angleDegrees))
        let rgb = options.tint.rgbComponents
        let inkColor = CGColor(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: opacity)

        context.saveGState()
        context.clip(to: rect)

        switch options.placement {
        case .diagonalTiled:
            drawDiagonalTiledWatermark(
                in: rect,
                context: context,
                text: trimmed,
                color: inkColor,
                angleDegrees: angle,
                fontScale: scale
            )
        case .centerDiagonal:
            drawCenterDiagonalWatermark(
                in: rect,
                context: context,
                text: trimmed,
                color: inkColor,
                angleDegrees: angle,
                fontScale: scale
            )
        case .bottomBanner:
            drawBottomBannerWatermark(
                in: rect,
                context: context,
                text: trimmed,
                rgb: rgb,
                opacity: opacity,
                fontScale: scale
            )
        }

        context.restoreGState()
    }

    private static func drawDiagonalTiledWatermark(
        in rect: CGRect,
        context: CGContext,
        text: String,
        color: CGColor,
        angleDegrees: CGFloat,
        fontScale: CGFloat
    ) {
        let shortEdge = min(rect.width, rect.height)
        let fontSize = max(9.0, min(42.0, shortEdge * 0.028 * fontScale))
        let line = makeWatermarkLine(text: text, fontSize: fontSize, color: color)
        let bounds = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds])
        let textWidth = max(40.0, ceil(bounds.width))
        let textHeight = max(fontSize, ceil(bounds.height))

        let colStep = textWidth + max(48.0, shortEdge * 0.14)
        let rowStep = max(textHeight * 3.4, shortEdge * 0.18)
        let span = hypot(rect.width, rect.height) * 0.85

        context.saveGState()
        context.translateBy(x: rect.midX, y: rect.midY)
        context.rotate(by: -angleDegrees * .pi / 180.0)

        var rowIndex = 0
        var y = -span
        while y <= span {
            let stagger = (rowIndex % 2 == 0) ? 0.0 : (colStep * 0.5)
            var x = -span - stagger
            while x <= span {
                context.textMatrix = .identity
                context.textPosition = CGPoint(x: x - textWidth * 0.5, y: y - textHeight * 0.35)
                CTLineDraw(line, context)
                x += colStep
            }
            y += rowStep
            rowIndex += 1
        }
        context.restoreGState()
    }

    private static func drawCenterDiagonalWatermark(
        in rect: CGRect,
        context: CGContext,
        text: String,
        color: CGColor,
        angleDegrees: CGFloat,
        fontScale: CGFloat
    ) {
        let shortEdge = min(rect.width, rect.height)
        let desiredSize = max(14.0, min(84.0, shortEdge * 0.072 * fontScale))
        let probeLine = makeWatermarkLine(text: text, fontSize: desiredSize, color: color)
        let probeWidth = max(1.0, CTLineGetBoundsWithOptions(probeLine, [.useGlyphPathBounds]).width)
        let maxAllowedWidth = hypot(rect.width, rect.height) * 0.72
        let fittedSize = probeWidth > maxAllowedWidth
            ? max(10.0, desiredSize * (maxAllowedWidth / probeWidth))
            : desiredSize

        let line = makeWatermarkLine(text: text, fontSize: fittedSize, color: color)
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))

        context.saveGState()
        context.translateBy(x: rect.midX, y: rect.midY)
        context.rotate(by: -angleDegrees * .pi / 180.0)

        // Crisp double-rule confidential stamp frame
        let padX = max(14.0, fittedSize * 0.65)
        let padY = max(8.0, fittedSize * 0.38)
        let frameRect = CGRect(
            x: -(width * 0.5 + padX),
            y: -((ascent + descent) * 0.5 + padY),
            width: width + padX * 2,
            height: ascent + descent + padY * 2
        )
        context.setStrokeColor(color)
        context.setLineWidth(max(1.2, fittedSize * 0.06))
        context.stroke(frameRect)

        context.textMatrix = .identity
        context.textPosition = CGPoint(x: -width * 0.5, y: -(ascent - descent) * 0.5)
        CTLineDraw(line, context)
        context.restoreGState()
    }

    private static func drawBottomBannerWatermark(
        in rect: CGRect,
        context: CGContext,
        text: String,
        rgb: (red: CGFloat, green: CGFloat, blue: CGFloat),
        opacity: CGFloat,
        fontScale: CGFloat
    ) {
        let shortEdge = min(rect.width, rect.height)
        let bannerHeight = max(20.0, min(52.0, shortEdge * 0.048 * (0.85 + fontScale * 0.15)))
        let bannerRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: bannerHeight)

        let bgAlpha = min(0.28, opacity * 0.45)
        context.setFillColor(CGColor(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: bgAlpha))
        context.fill(bannerRect)

        let ruleAlpha = min(0.65, opacity * 1.35)
        context.setStrokeColor(CGColor(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: ruleAlpha))
        context.setLineWidth(max(0.75, bannerHeight * 0.03))
        context.move(to: CGPoint(x: bannerRect.minX, y: bannerRect.maxY))
        context.addLine(to: CGPoint(x: bannerRect.maxX, y: bannerRect.maxY))
        context.strokePath()

        let textAlpha = min(0.92, max(0.45, opacity * 2.1))
        let inkColor = CGColor(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: textAlpha)
        let desiredSize = max(8.5, min(20.0, bannerHeight * 0.42 * fontScale))
        let probeLine = makeWatermarkLine(text: text, fontSize: desiredSize, color: inkColor)
        let probeWidth = max(1.0, CTLineGetBoundsWithOptions(probeLine, []).width)
        let maxTextWidth = max(24.0, rect.width * 0.90)
        let fittedSize = probeWidth > maxTextWidth
            ? max(7.5, desiredSize * (maxTextWidth / probeWidth))
            : desiredSize

        let line = makeWatermarkLine(text: text, fontSize: fittedSize, color: inkColor)
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        var leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))

        context.textMatrix = .identity
        context.textPosition = CGPoint(
            x: rect.midX - width * 0.5,
            y: bannerRect.midY - (ascent - descent) * 0.5
        )
        CTLineDraw(line, context)
    }

    private static func makeWatermarkLine(
        text: String,
        fontSize: CGFloat,
        color: CGColor
    ) -> CTLine {
        let baseFont = CTFontCreateUIFontForLanguage(.system, fontSize, nil)
            ?? CTFontCreateWithName("HelveticaNeue-Bold" as CFString, fontSize, nil)
        let boldFont = CTFontCreateCopyWithSymbolicTraits(
            baseFont,
            fontSize,
            nil,
            .traitBold,
            .traitBold
        ) ?? baseFont

        let attrs: [CFString: Any] = [
            kCTFontAttributeName: boldFont,
            kCTForegroundColorAttributeName: color,
            kCTKernAttributeName: max(0.4, fontSize * 0.045),
        ]
        guard let attrStr = CFAttributedStringCreate(nil, text as CFString, attrs as CFDictionary) else {
            return CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, "" as CFString, nil)!)
        }
        return CTLineCreateWithAttributedString(attrStr)
    }

    // MARK: - Image Format Helpers

    private static func isSupportedRasterImageType(identifier: String, filename: String) -> Bool {
        if let utType = UTType(identifier) {
            if utType == .svg || utType == .gif {
                return false
            }
            if utType.conforms(to: .image) {
                return true
            }
        }
        let ext = (filename as NSString).pathExtension.lowercased()
        return ImagePrivacyHelper.supportedExtensions.contains(ext)
    }

    private static func resolveOutputFormat(
        sourceFormatIdentifier: String,
        filename: String,
        contentType: String,
        preserveAlpha: Bool
    ) -> (UTType, String, String) {
        if preserveAlpha {
            let pngBase = ImagePrivacyHelper.replacingExtension(of: filename, with: "png")
            return (.png, ComposeWatermarkHelper.watermarkedFilename(from: pngBase, contentType: "image/png"), "image/png")
        }

        if sourceFormatIdentifier == UTType.heic.identifier,
           let supported = CGImageDestinationCopyTypeIdentifiers() as? [String],
           supported.contains(UTType.heic.identifier) {
            let heicBase = ImagePrivacyHelper.replacingExtension(of: filename, with: "heic")
            return (.heic, ComposeWatermarkHelper.watermarkedFilename(from: heicBase, contentType: "image/heic"), "image/heic")
        }

        let ext = (filename as NSString).pathExtension.lowercased()
        let outExt = (ext == "jpeg") ? "jpeg" : "jpg"
        let jpgBase = ImagePrivacyHelper.replacingExtension(of: filename, with: outExt)
        return (.jpeg, ComposeWatermarkHelper.watermarkedFilename(from: jpgBase, contentType: "image/jpeg"), "image/jpeg")
    }
}
