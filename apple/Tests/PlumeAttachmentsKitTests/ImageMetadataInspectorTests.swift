import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import PlumeModels
@testable import PlumeAttachmentsKit

@Suite("Image EXIF & Metadata Inspector")
struct ImageMetadataInspectorTests {
    @Test func detectsSupportedImageAttachmentsByMimeAndExtension() {
        #expect(ImageMetadataInspectorEngine.isImageAttachment(filename: "IMG_4821.HEIC", contentType: "application/octet-stream"))
        #expect(ImageMetadataInspectorEngine.isImageAttachment(filename: "receipt.jpg", contentType: "image/jpeg"))
        #expect(ImageMetadataInspectorEngine.isImageAttachment(filename: "scan.JPEG", contentType: "application/octet-stream"))
        #expect(ImageMetadataInspectorEngine.isImageAttachment(filename: "logo.png", contentType: "image/png"))
        #expect(ImageMetadataInspectorEngine.isImageAttachment(filename: "archive-scan.tiff", contentType: "image/tiff"))
        #expect(ImageMetadataInspectorEngine.isImageAttachment(filename: "banner.webp", contentType: "image/webp"))
        #expect(ImageMetadataInspectorEngine.isImageAttachment(filename: "anim.gif", contentType: "image/gif"))
        #expect(ImageMetadataInspectorEngine.isImageAttachment(filename: "noext", contentType: "image/heic"))

        #expect(!ImageMetadataInspectorEngine.isImageAttachment(filename: "contract.pdf", contentType: "application/pdf"))
        #expect(!ImageMetadataInspectorEngine.isImageAttachment(filename: "bundle.zip", contentType: "application/zip"))
        #expect(!ImageMetadataInspectorEngine.isImageAttachment(filename: "notes.txt", contentType: "text/plain"))
        #expect(!ImageMetadataInspectorEngine.isImageAttachment(filename: "vector.svg", contentType: "image/svg+xml"))
    }

    @Test func inspectsDemoPhotoWithGpsCameraSerialAndTimestamps() {
        let data = ImageMetadataInspectorEngine.makeDemoPhotoWithMetadata()
        #expect(!data.isEmpty)

        let report = ImageMetadataInspectorEngine.inspect(
            data: data,
            filename: "SF-Bridge-Site-Photo.jpg",
            isDemoSample: true
        )
        #expect(report != nil)
        guard let report else { return }

        #expect(report.filename == "SF-Bridge-Site-Photo.jpg")
        #expect(report.isDemoSample)
        #expect(report.pixelWidth == 1280)
        #expect(report.pixelHeight == 860)
        #expect(report.byteSize == data.count)
        #expect(report.riskLevel == .high)
        #expect(report.sensitiveCount > 0)

        let gps = report.gpsDecimalSummary ?? ""
        #expect(gps.contains("37.7749"))
        #expect(gps.contains("-122.4194"))

        let gpsEntries = report.entries.filter { $0.category == .locationGps }
        #expect(!gpsEntries.isEmpty)
        #expect(gpsEntries.contains(where: { $0.value.contains("16.4") }))

        let cameraEntries = report.entries.filter { $0.category == .cameraLens }
        #expect(cameraEntries.contains(where: { $0.value.contains("Apple") }))
        #expect(cameraEntries.contains(where: { $0.value.contains("iPhone 16 Pro") }))
        #expect(cameraEntries.contains(where: { $0.rawKey.contains("BodySerialNumber") }))

        let captureEntries = report.entries.filter { $0.category == .captureSoftware }
        #expect(captureEntries.contains(where: { $0.rawKey.contains("DateTimeOriginal") }))
        #expect(captureEntries.contains(where: { $0.rawKey.contains("Software") }))
        #expect(captureEntries.contains(where: { $0.rawKey.contains("Artist") || $0.rawKey.contains("Copyright") }))

        let iptcEntries = report.entries.filter { $0.category == .iptcXmp }
        #expect(iptcEntries.contains(where: { $0.value.contains("San Francisco") }))
    }

    @Test func selectiveGpsScrubRemovesGpsButKeepsCameraAndSerialTags() {
        let data = ImageMetadataInspectorEngine.makeDemoPhotoWithMetadata()
        let options = ImageMetadataScrubOptions(
            stripGps: true,
            stripCameraAndSerial: false,
            stripTimestamps: false,
            stripIptcAndXmp: false,
            preserveOrientation: true
        )

        let result = ImageMetadataInspectorEngine.scrub(
            data: data,
            filename: "photo.jpg",
            contentType: "image/jpeg",
            options: options
        )
        #expect(result != nil)
        guard let result else { return }

        #expect(result.suggestedFilename == "photo-clean.jpg")
        #expect(result.after.gpsDecimalSummary == nil)
        #expect(result.after.entries.filter { $0.category == .locationGps }.isEmpty)

        let remainingCamera = result.after.entries.filter { $0.category == .cameraLens }
        #expect(remainingCamera.contains(where: { $0.value.contains("iPhone 16 Pro") }))
        #expect(remainingCamera.contains(where: { $0.rawKey.contains("BodySerialNumber") }))
        #expect(result.after.riskLevel == .high) // BodySerialNumber preserved
    }

    @Test func fullScrubRemovesAllSensitiveMetadataAndDropsRiskToClean() {
        let data = ImageMetadataInspectorEngine.makeDemoPhotoWithMetadata()
        let options = ImageMetadataScrubOptions()

        let result = ImageMetadataInspectorEngine.scrub(
            data: data,
            filename: "site-photo.JPG",
            contentType: "image/jpeg",
            options: options
        )
        #expect(result != nil)
        guard let result else { return }

        #expect(result.suggestedFilename == "site-photo-clean.jpg")
        #expect(result.contentType == "image/jpeg")
        #expect(result.after.gpsDecimalSummary == nil)
        #expect(result.after.sensitiveCount == 0)
        #expect(result.after.xmpTagCount == 0)
        #expect(result.after.riskLevel == .clean)
        #expect(result.removedTagCount == result.before.sensitiveCount)
        #expect(result.after.entries.allSatisfy { !$0.isSensitive })
        #expect(!result.after.entries.isEmpty) // technical entries remain
    }

    @Test func isRemovedByMatchesOptionsAcrossCategories() {
        let gpsEntry = ImageMetadataEntry(category: .locationGps, key: "GPS", rawKey: "GPS", value: "37,-122", isSensitive: true, scrubScope: .gps)
        let camEntry = ImageMetadataEntry(category: .cameraLens, key: "Model", rawKey: "TIFF.Model", value: "iPhone", isSensitive: true, scrubScope: .cameraAndSerial)
        let timeEntry = ImageMetadataEntry(category: .captureSoftware, key: "Date", rawKey: "Exif.DateTimeOriginal", value: "2026:12:28", isSensitive: true, scrubScope: .timestamps)
        let iptcEntry = ImageMetadataEntry(category: .iptcXmp, key: "City", rawKey: "IPTC.City", value: "SF", isSensitive: true, scrubScope: .iptcAndXmp)
        let techEntry = ImageMetadataEntry(category: .technicalColor, key: "Dimensions", rawKey: "PixelWidth/Height", value: "100x100", isSensitive: false, scrubScope: .nonSensitive)

        let gpsOnly = ImageMetadataScrubOptions(stripGps: true, stripCameraAndSerial: false, stripTimestamps: false, stripIptcAndXmp: false)
        #expect(gpsEntry.isRemovedBy(options: gpsOnly))
        #expect(!camEntry.isRemovedBy(options: gpsOnly))
        #expect(!timeEntry.isRemovedBy(options: gpsOnly))
        #expect(!iptcEntry.isRemovedBy(options: gpsOnly))
        #expect(!techEntry.isRemovedBy(options: gpsOnly))
    }

    @Test func preservesPngFormatAlphaTransparencyAndStripsPngTextTags() {
        let pngData = makeAlphaPngWithMetadata()
        #expect(!pngData.isEmpty)

        let before = ImageMetadataInspectorEngine.inspect(data: pngData, filename: "badge.png")
        #expect(before != nil)
        #expect(before?.hasAlpha == true)
        #expect(before?.riskLevel == .caution)
        #expect((before?.sensitiveCount ?? 0) >= 2)

        let result = ImageMetadataInspectorEngine.scrub(
            data: pngData,
            filename: "badge.png",
            contentType: "image/png",
            options: ImageMetadataScrubOptions()
        )
        #expect(result != nil)
        guard let result else { return }

        #expect(result.suggestedFilename == "badge-clean.png")
        #expect(result.contentType == "image/png")
        #expect(result.after.formatDisplayName == "PNG")
        #expect(result.after.hasAlpha == true)
        #expect(result.after.sensitiveCount == 0)
        #expect(result.after.riskLevel == .clean)
    }

    @Test func bakesRotatedExifOrientationIntoVisualDimensions() {
        let rotatedJpeg = makeRotatedJpeg(rawWidth: 80, rawHeight: 40, orientation: 6)
        #expect(!rotatedJpeg.isEmpty)

        let before = ImageMetadataInspectorEngine.inspect(data: rotatedJpeg, filename: "rotated.jpg")
        #expect(before?.orientation == 6)
        #expect(before?.pixelWidth == 40)
        #expect(before?.pixelHeight == 80)

        let result = ImageMetadataInspectorEngine.scrub(
            data: rotatedJpeg,
            filename: "rotated.jpg",
            contentType: "image/jpeg",
            options: ImageMetadataScrubOptions(preserveOrientation: true)
        )
        #expect(result != nil)
        #expect(result?.after.orientation == 1)
        #expect(result?.after.pixelWidth == 40)
        #expect(result?.after.pixelHeight == 80)
    }

    @Test func nonImageOrCorruptBytesReturnNilSafely() {
        let garbage = Data("not-an-image-payload".utf8)
        let svg = Data("<svg xmlns=\"http://www.w3.org/2000/svg\"></svg>".utf8)

        #expect(ImageMetadataInspectorEngine.inspect(data: Data(), filename: "empty.jpg") == nil)
        #expect(ImageMetadataInspectorEngine.inspect(data: garbage, filename: "corrupt.jpg") == nil)
        #expect(ImageMetadataInspectorEngine.inspect(data: svg, filename: "vector.svg") == nil)

        #expect(ImageMetadataInspectorEngine.scrub(data: Data(), filename: "empty.jpg", contentType: "image/jpeg") == nil)
        #expect(ImageMetadataInspectorEngine.scrub(data: garbage, filename: "corrupt.jpg", contentType: "image/jpeg") == nil)
    }

    @Test func rendersBilingualMarkdownReport() {
        let data = ImageMetadataInspectorEngine.makeDemoPhotoWithMetadata()
        guard let report = ImageMetadataInspectorEngine.inspect(data: data, filename: "site-photo.jpg") else {
            Issue.record("Expected non-nil report")
            return
        }

        let enMd = ImageMetadataInspectorEngine.renderMarkdownReport(report, localeCode: "en")
        #expect(enMd.contains("Image EXIF & Metadata Audit Report"))
        #expect(enMd.contains("`site-photo.jpg`"))
        #expect(enMd.contains("37.7749"))

        let zhMd = ImageMetadataInspectorEngine.renderMarkdownReport(report, localeCode: "zh-Hans")
        #expect(zhMd.contains("图片 EXIF 与设备元数据审计报告"))
        #expect(zhMd.contains("`site-photo.jpg`"))
        #expect(zhMd.contains("37.7749"))
    }

    @Test func localizationTablesHaveExactKeyAndPlaceholderParity() {
        let enKeys = Set(ImageMetadataInspectorL10n.enTable.keys)
        let zhKeys = Set(ImageMetadataInspectorL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)

        for key in enKeys {
            let enValue = ImageMetadataInspectorL10n.enTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let zhValue = ImageMetadataInspectorL10n.zhHansTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            #expect(!enValue.isEmpty, "Empty EN value for key: \(key)")
            #expect(!zhValue.isEmpty, "Empty ZH value for key: \(key)")
            #expect(formatPlaceholders(in: enValue) == formatPlaceholders(in: zhValue), "Placeholder mismatch for key: \(key)")
        }
    }

    // MARK: - Helpers

    private func formatPlaceholders(in template: String) -> [String] {
        var result: [String] = []
        var idx = template.startIndex
        while idx < template.endIndex {
            if template[idx] == "%" {
                let next = template.index(after: idx)
                if next < template.endIndex {
                    if template[next] == "@" {
                        result.append("%@")
                        idx = template.index(after: next)
                        continue
                    }
                    if template[next...].hasPrefix("lld") {
                        result.append("%lld")
                        idx = template.index(next, offsetBy: 3)
                        continue
                    }
                }
            }
            idx = template.index(after: idx)
        }
        return result
    }

    private func makeAlphaPngWithMetadata() -> Data {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 64 * 4,
            space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return Data() }
        ctx.clear(CGRect(x: 0, y: 0, width: 64, height: 64))
        ctx.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 0.75))
        ctx.fillEllipse(in: CGRect(x: 8, y: 8, width: 48, height: 48))
        guard let cgImage = ctx.makeImage() else { return Data() }

        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out as CFMutableData, UTType.png.identifier as CFString, 1, nil) else {
            return Data()
        }
        let props: [CFString: Any] = [
            kCGImagePropertyPNGDictionary: [
                kCGImagePropertyPNGAuthor: "Design Team",
                kCGImagePropertyPNGSoftware: "Figma Export",
                kCGImagePropertyPNGCreationTime: "2026:12:28 10:00:00",
            ] as [CFString: Any],
        ]
        CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
        return CGImageDestinationFinalize(dest) ? (out as Data) : Data()
    }

    private func makeRotatedJpeg(rawWidth: Int, rawHeight: Int, orientation: Int) -> Data {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: rawWidth, height: rawHeight, bitsPerComponent: 8, bytesPerRow: rawWidth * 4,
            space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return Data() }
        ctx.setFillColor(CGColor(red: 0.4, green: 0.6, blue: 0.8, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: rawWidth, height: rawHeight))
        guard let cgImage = ctx.makeImage() else { return Data() }

        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return Data()
        }
        let props: [CFString: Any] = [
            kCGImagePropertyOrientation: orientation,
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFOrientation: orientation,
                kCGImagePropertyTIFFMake: "Apple",
            ] as [CFString: Any],
        ]
        CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
        return CGImageDestinationFinalize(dest) ? (out as Data) : Data()
    }
}
