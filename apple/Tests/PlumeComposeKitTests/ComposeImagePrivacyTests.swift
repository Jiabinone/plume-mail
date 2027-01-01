import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import PlumeModels
@testable import PlumeComposeKit

@Suite("Compose Image Privacy Scrubber")
struct ComposeImagePrivacyTests {

    @Test func inspectsDemoImageWithGpsCameraAndTimestamp() {
        let demoData = ComposeImagePrivacyEngine.makeDemoImageWithGPS()
        #expect(!demoData.isEmpty)

        let summary = ComposeImagePrivacyEngine.inspect(data: demoData, filename: "photo.jpg")
        #expect(summary.isSupportedImage)
        #expect(summary.pixelWidth == 1600)
        #expect(summary.pixelHeight == 1200)
        #expect(summary.byteSize == demoData.count)
        #expect(summary.hasGps)
        #expect(summary.gpsSummary == "37.77°, -122.42°")
        #expect(summary.cameraModel == "Apple iPhone 15 Pro")
        #expect(summary.captureTimestamp == "2026:12:28 16:42:10")
        #expect(summary.sensitiveTagCount > 0)
        #expect(!summary.isAlreadyCleaned)
    }

    @Test func inspectFromLocalFileUrlMatchesDataInspection() throws {
        let demoData = ComposeImagePrivacyEngine.makeDemoImageWithGPS()
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("plume-image-privacy-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let fileURL = tempDir.appendingPathComponent("sample.jpg")
        try demoData.write(to: fileURL)

        let fileSummary = ComposeImagePrivacyEngine.inspect(fileURL: fileURL)
        let dataSummary = ComposeImagePrivacyEngine.inspect(data: demoData, filename: "sample.jpg")
        #expect(fileSummary == dataSummary)
    }

    @Test func scrubAllMetadataStripsGpsExifTiffAndIptc() {
        let demoData = ComposeImagePrivacyEngine.makeDemoImageWithGPS()
        let options = ImagePrivacyOptions(
            stripGps: true,
            stripExifAndDevice: true,
            preset: .original,
            jpegQuality: 0.90
        )

        let result = ComposeImagePrivacyEngine.scrubAndOptimize(
            data: demoData,
            filename: "vacation.jpg",
            contentType: "image/jpeg",
            options: options
        )
        #expect(result != nil)
        guard let result else { return }

        #expect(result.filename == "vacation.jpg")
        #expect(result.contentType == "image/jpeg")
        #expect(result.after.isSupportedImage)
        #expect(result.after.pixelWidth == 1600)
        #expect(result.after.pixelHeight == 1200)
        #expect(!result.after.hasGps)
        #expect(result.after.gpsSummary == nil)
        #expect(result.after.cameraModel == nil)
        #expect(result.after.captureTimestamp == nil)
        #expect(result.after.sensitiveTagCount == 0)
        #expect(result.after.isAlreadyCleaned)
        #expect(result.removedSensitiveTagCount == result.before.sensitiveTagCount)
    }

    @Test func stripGpsOnlyPreservesCameraAndTimestampWhileRemovingGps() {
        let demoData = ComposeImagePrivacyEngine.makeDemoImageWithGPS()
        let options = ImagePrivacyOptions(
            stripGps: true,
            stripExifAndDevice: false,
            preset: .original,
            jpegQuality: 0.90
        )

        let result = ComposeImagePrivacyEngine.scrubAndOptimize(
            data: demoData,
            filename: "vacation.jpg",
            contentType: "image/jpeg",
            options: options
        )
        #expect(result != nil)
        guard let result else { return }

        #expect(!result.after.hasGps)
        #expect(result.after.gpsSummary == nil)
        #expect(result.after.cameraModel == "Apple iPhone 15 Pro")
        #expect(result.after.captureTimestamp == "2026:12:28 16:42:10")
        #expect(result.removedSensitiveTagCount > 0)
    }

    @Test func resizePresetsDownscaleAndPreserveAspectRatioAndReduceBytes() {
        let demoData = ComposeImagePrivacyEngine.makeDemoImageWithGPS()

        let compact = ComposeImagePrivacyEngine.scrubAndOptimize(
            data: demoData,
            filename: "photo.jpg",
            contentType: "image/jpeg",
            options: ImagePrivacyOptions(
                stripGps: true,
                stripExifAndDevice: true,
                preset: .compact1024,
                jpegQuality: 0.76
            )
        )
        #expect(compact != nil)
        if let compact {
            #expect(max(compact.after.pixelWidth, compact.after.pixelHeight) <= 1024)
            #expect(compact.after.pixelWidth == 1024)
            #expect(compact.after.pixelHeight == 768)
            #expect(compact.data.count < demoData.count)
            #expect(compact.savedBytes > 0)
        }

        let small = ComposeImagePrivacyEngine.scrubAndOptimize(
            data: demoData,
            filename: "photo.jpg",
            contentType: "image/jpeg",
            options: ImagePrivacyOptions(
                stripGps: true,
                stripExifAndDevice: true,
                preset: .small800,
                jpegQuality: 0.70
            )
        )
        #expect(small != nil)
        if let small {
            #expect(max(small.after.pixelWidth, small.after.pixelHeight) <= 800)
            #expect(small.after.pixelWidth == 800)
            #expect(small.after.pixelHeight == 600)
            #expect(small.data.count < demoData.count)
        }
    }

    @Test func bakesExifOrientationIntoVisualPixels() throws {
        // Create a 200x100 landscape bitmap tagged with EXIF Orientation 6 (90° CW -> visual 100x200).
        let orientedData = try makeJpegWithOrientation(width: 200, height: 100, orientation: 6)

        let before = ComposeImagePrivacyEngine.inspect(data: orientedData, filename: "rotated.jpg")
        #expect(before.isSupportedImage)
        #expect(before.pixelWidth == 100)
        #expect(before.pixelHeight == 200)

        let result = ComposeImagePrivacyEngine.scrubAndOptimize(
            data: orientedData,
            filename: "rotated.jpg",
            contentType: "image/jpeg",
            options: ImagePrivacyOptions(stripGps: true, stripExifAndDevice: true, preset: .original)
        )
        #expect(result != nil)
        guard let result else { return }

        #expect(result.after.pixelWidth == 100)
        #expect(result.after.pixelHeight == 200)
        #expect(result.after.isAlreadyCleaned)
    }

    @Test func preservesPngTransparencyAndStripsMetadata() throws {
        let pngData = try makeTransparentPngWithMetadata(width: 1200, height: 900)
        let before = ComposeImagePrivacyEngine.inspect(data: pngData, filename: "badge.png")
        #expect(before.isSupportedImage)
        #expect(before.hasGps)

        let result = ComposeImagePrivacyEngine.scrubAndOptimize(
            data: pngData,
            filename: "badge.png",
            contentType: "image/png",
            options: ImagePrivacyOptions(
                stripGps: true,
                stripExifAndDevice: true,
                preset: .small800,
                jpegQuality: 0.70
            )
        )
        #expect(result != nil)
        guard let result else { return }

        #expect(result.contentType == "image/png")
        #expect(result.filename == "badge.png")
        #expect(!result.after.hasGps)
        #expect(result.after.sensitiveTagCount == 0)
        #expect(result.after.pixelWidth == 800)
        #expect(result.after.pixelHeight == 600)

        // Verify top-left corner pixel retains zero alpha transparency.
        guard let src = CGImageSourceCreateWithData(result.data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            Issue.record("Failed to decode scrubbed PNG")
            return
        }
        let alphaInfo = cgImage.alphaInfo
        let hasAlpha = alphaInfo == .premultipliedLast || alphaInfo == .last || alphaInfo == .premultipliedFirst || alphaInfo == .first
        #expect(hasAlpha)
        #expect(topLeftAlphaByte(of: cgImage) == 0)
    }

    @Test func nonImageBytesReturnUnsupportedAndNilSafely() {
        let pdfLike = Data("%PDF-1.4\n1 0 obj\n<< /Type /Catalog >>\nendobj\n".utf8)
        let summary = ComposeImagePrivacyEngine.inspect(data: pdfLike, filename: "contract.pdf")
        #expect(!summary.isSupportedImage)
        #expect(!summary.hasGps)
        #expect(summary.sensitiveTagCount == 0)

        let result = ComposeImagePrivacyEngine.scrubAndOptimize(
            data: pdfLike,
            filename: "contract.pdf",
            contentType: "application/pdf"
        )
        #expect(result == nil)

        let emptyResult = ComposeImagePrivacyEngine.scrubAndOptimize(
            data: Data(),
            filename: "empty.jpg",
            contentType: "image/jpeg"
        )
        #expect(emptyResult == nil)
    }

    @Test func helperClassifiesSupportedImageAttachmentsCorrectly() {
        #expect(ImagePrivacyHelper.isImageAttachment(ComposeAttachment(filename: "photo.jpg", sizeBytes: 100)))
        #expect(ImagePrivacyHelper.isImageAttachment(ComposeAttachment(filename: "IMG_102.HEIC", sizeBytes: 100)))
        #expect(ImagePrivacyHelper.isImageAttachment(ComposeAttachment(filename: "scan.tiff", sizeBytes: 100)))
        #expect(ImagePrivacyHelper.isImageAttachment(ComposeAttachment(filename: "logo.png", sizeBytes: 100)))
        #expect(ImagePrivacyHelper.isImageAttachment(ComposeAttachment(filename: "blob", contentType: "image/webp", sizeBytes: 100)))

        #expect(!ImagePrivacyHelper.isImageAttachment(ComposeAttachment(filename: "vector.svg", contentType: "image/svg+xml", sizeBytes: 100)))
        #expect(!ImagePrivacyHelper.isImageAttachment(ComposeAttachment(filename: "anim.gif", contentType: "image/gif", sizeBytes: 100)))
        #expect(!ImagePrivacyHelper.isImageAttachment(ComposeAttachment(filename: "report.pdf", sizeBytes: 100)))
        #expect(!ImagePrivacyHelper.isImageAttachment(ComposeAttachment(filename: "archive.zip", sizeBytes: 100)))
    }

    @Test func composeImagePrivacyL10nEnAndZhParity() throws {
        let enKeys = Set(ComposeImagePrivacyL10n.enTable.keys)
        let zhKeys = Set(ComposeImagePrivacyL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)

        let placeholderRegex = try NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
        for key in enKeys {
            let enVal = ComposeImagePrivacyL10n.enTable[key]!
            let zhVal = ComposeImagePrivacyL10n.zhHansTable[key]!
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            let enMatches = placeholderRegex.matches(
                in: enVal,
                range: NSRange(enVal.startIndex..., in: enVal)
            ).map { String(enVal[Range($0.range, in: enVal)!]) }
            let zhMatches = placeholderRegex.matches(
                in: zhVal,
                range: NSRange(zhVal.startIndex..., in: zhVal)
            ).map { String(zhVal[Range($0.range, in: zhVal)!]) }
            #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
        }

        #expect(ComposeImagePrivacyL10n.string("image_privacy.popover.title", localeCode: "en") == "Image Privacy & Resize")
        #expect(ComposeImagePrivacyL10n.string("image_privacy.popover.title", localeCode: "zh-Hans") == "图片隐私脱敏与压缩")
    }

    // MARK: - Test Image Fixtures

    private func makeJpegWithOrientation(width: Int, height: Int, orientation: Int) throws -> Data {
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw TestImageError.contextCreationFailed
        }
        ctx.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.85, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let cgImage = ctx.makeImage() else {
            throw TestImageError.contextCreationFailed
        }

        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw TestImageError.destinationCreationFailed
        }
        let props: [CFString: Any] = [
            kCGImagePropertyOrientation: orientation,
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFOrientation: orientation,
                kCGImagePropertyTIFFModel: "TestCam",
            ],
            kCGImageDestinationLossyCompressionQuality: 0.9,
        ]
        CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            throw TestImageError.destinationCreationFailed
        }
        return out as Data
    }

    private func makeTransparentPngWithMetadata(width: Int, height: Int) throws -> Data {
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw TestImageError.contextCreationFailed
        }
        ctx.clear(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(CGColor(red: 0.9, green: 0.3, blue: 0.2, alpha: 1.0))
        ctx.fillEllipse(in: CGRect(x: width / 4, y: height / 4, width: width / 2, height: height / 2))
        guard let cgImage = ctx.makeImage() else {
            throw TestImageError.contextCreationFailed
        }

        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out as CFMutableData, UTType.png.identifier as CFString, 1, nil) else {
            throw TestImageError.destinationCreationFailed
        }
        let props: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 35.6895,
                kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 139.6917,
                kCGImagePropertyGPSLongitudeRef: "E",
            ],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2026:12:01 09:30:00",
            ],
        ]
        CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            throw TestImageError.destinationCreationFailed
        }
        return out as Data
    }

    private func topLeftAlphaByte(of image: CGImage) -> UInt8? {
        let cs = CGColorSpaceCreateDeviceRGB()
        var pixel = [UInt8](repeating: 255, count: 4)
        let ok = pixel.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(
                data: buf.baseAddress,
                width: 1,
                height: 1,
                bitsPerComponent: 8,
                bytesPerRow: 4,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else {
                return false
            }
            ctx.clear(CGRect(x: 0, y: 0, width: 1, height: 1))
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: CGFloat(image.width), height: CGFloat(image.height)))
            return true
        }
        return ok ? pixel[3] : nil
    }

    private enum TestImageError: Error {
        case contextCreationFailed
        case destinationCreationFailed
    }
}
