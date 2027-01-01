import CoreGraphics
import Foundation
import PlumeModels
import ImageIO
import UniformTypeIdentifiers

/// Pure Apple `ImageIO` / `CoreGraphics` engine for inspecting, scrubbing EXIF/GPS/TIFF/IPTC/XMP
/// metadata, baking visual orientation, and smartly resizing/compressing image attachments.
public enum ComposeImagePrivacyEngine: Sendable {
    private static let cachedDemoImageData: Data = buildDemoImageWithGPS()

    private static let nonSensitiveTiffKeys: Set<String> = [
        kCGImagePropertyTIFFOrientation as String,
        kCGImagePropertyTIFFXResolution as String,
        kCGImagePropertyTIFFYResolution as String,
        kCGImagePropertyTIFFResolutionUnit as String,
        kCGImagePropertyTIFFCompression as String,
        kCGImagePropertyTIFFPhotometricInterpretation as String,
    ]

    private static let nonSensitiveExifKeys: Set<String> = [
        kCGImagePropertyExifPixelXDimension as String,
        kCGImagePropertyExifPixelYDimension as String,
        kCGImagePropertyExifColorSpace as String,
        kCGImagePropertyExifComponentsConfiguration as String,
        kCGImagePropertyExifVersion as String,
        kCGImagePropertyExifFlashPixVersion as String,
    ]

    // MARK: - Inspection

    /// Inspects image metadata without decoding the full bitmap.
    public static func inspect(data: Data, filename: String) -> ImagePrivacyMetadataSummary {
        guard !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return .unsupported(byteSize: data.count)
        }
        return inspect(source: source, byteSize: data.count, filename: filename)
    }

    /// Inspects image metadata directly from a local file URL without loading the full bitmap.
    public static func inspect(fileURL: URL) -> ImagePrivacyMetadataSummary {
        let byteSize = (try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize)
            ?? ((try? Data(contentsOf: fileURL, options: .mappedIfSafe).count) ?? 0)
        guard let source = CGImageSourceCreateWithURL(fileURL as CFURL, nil) else {
            return .unsupported(byteSize: byteSize)
        }
        return inspect(source: source, byteSize: byteSize, filename: fileURL.lastPathComponent)
    }

    private static func inspect(
        source: CGImageSource,
        byteSize: Int,
        filename: String
    ) -> ImagePrivacyMetadataSummary {
        guard CGImageSourceGetCount(source) > 0,
              let typeIdentifier = CGImageSourceGetType(source) as String?,
              isSupportedImageType(identifier: typeIdentifier, filename: filename),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return .unsupported(byteSize: byteSize)
        }

        let rawWidth = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let rawHeight = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        guard rawWidth > 0, rawHeight > 0 else {
            return .unsupported(byteSize: byteSize)
        }

        let tiffDict = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let exifDict = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let gpsDict = props[kCGImagePropertyGPSDictionary] as? [CFString: Any]
        let iptcDict = props[kCGImagePropertyIPTCDictionary] as? [CFString: Any]
        let makerAppleDict = props[kCGImagePropertyMakerAppleDictionary] as? [CFString: Any]
        let makerNikonDict = props[kCGImagePropertyMakerNikonDictionary] as? [CFString: Any]
        let makerCanonDict = props[kCGImagePropertyMakerCanonDictionary] as? [CFString: Any]

        let rawOrientation = (props[kCGImagePropertyOrientation] as? NSNumber)?.intValue
            ?? (tiffDict?[kCGImagePropertyTIFFOrientation] as? NSNumber)?.intValue
            ?? 1
        let swapsAxes = (5...8).contains(rawOrientation)
        let visualWidth = swapsAxes ? rawHeight : rawWidth
        let visualHeight = swapsAxes ? rawWidth : rawHeight

        let gpsCount = gpsDict?.count ?? 0
        let hasGps = gpsCount > 0
        let gpsSummary = formatGpsSummary(from: gpsDict)
        let cameraModel = extractCameraModel(tiffDict: tiffDict, exifDict: exifDict)
        let captureTimestamp = extractCaptureTimestamp(exifDict: exifDict, tiffDict: tiffDict)

        let sensitiveExifCount = countSensitiveKeys(in: exifDict, ignoring: nonSensitiveExifKeys)
        let sensitiveTiffCount = countSensitiveKeys(in: tiffDict, ignoring: nonSensitiveTiffKeys)
        let iptcCount = iptcDict?.count ?? 0
        let makerCount = (makerAppleDict?.count ?? 0) + (makerNikonDict?.count ?? 0) + (makerCanonDict?.count ?? 0)
        let xmpTagCount = countNonStructuralXmpTags(in: source)

        let sensitiveTagCount = gpsCount + sensitiveExifCount + sensitiveTiffCount + iptcCount + makerCount + xmpTagCount
        let isAlreadyCleaned = !hasGps && sensitiveTagCount == 0 && cameraModel == nil && captureTimestamp == nil

        return ImagePrivacyMetadataSummary(
            isSupportedImage: true,
            formatIdentifier: typeIdentifier,
            pixelWidth: visualWidth,
            pixelHeight: visualHeight,
            byteSize: byteSize,
            hasGps: hasGps,
            gpsSummary: gpsSummary,
            cameraModel: cameraModel,
            captureTimestamp: captureTimestamp,
            sensitiveTagCount: sensitiveTagCount,
            isAlreadyCleaned: isAlreadyCleaned
        )
    }

    // MARK: - Scrubbing & Optimization

    /// Strips sensitive metadata, bakes visual EXIF orientation into pixel data, and optionally
    /// downscales/recompresses the image according to `options`.
    public static func scrubAndOptimize(
        data: Data,
        filename: String,
        contentType: String,
        options: ImagePrivacyOptions = ImagePrivacyOptions()
    ) -> ImageOptimizationResult? {
        let before = inspect(data: data, filename: filename)
        guard before.isSupportedImage,
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }

        let originalMaxEdge = max(before.pixelWidth, before.pixelHeight)
        let targetMaxEdge: Int
        if let presetCap = options.preset.maxEdgePixels {
            targetMaxEdge = max(1, min(originalMaxEdge, presetCap))
        } else {
            targetMaxEdge = max(1, originalMaxEdge)
        }

        let cgImage: CGImage
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: targetMaxEdge,
        ]
        if let rendered = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) {
            cgImage = rendered
        } else if let fallback = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            cgImage = fallback
        } else {
            return nil
        }

        let (destType, outFilename, outContentType) = resolveOutputFormat(
            sourceFormatIdentifier: before.formatIdentifier,
            filename: filename,
            contentType: contentType,
            cgImage: cgImage,
            options: options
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

        let destProps = buildDestinationProperties(
            source: source,
            destType: destType,
            pixelWidth: cgImage.width,
            pixelHeight: cgImage.height,
            options: options
        )

        CGImageDestinationAddImage(destination, cgImage, destProps as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return nil
        }

        let encodedData = outData as Data
        let after = inspect(data: encodedData, filename: outFilename)
        let savedBytes = max(0, before.byteSize - after.byteSize)
        let removedSensitiveTagCount = max(0, before.sensitiveTagCount - after.sensitiveTagCount)

        return ImageOptimizationResult(
            data: encodedData,
            filename: outFilename,
            contentType: outContentType,
            before: before,
            after: after,
            savedBytes: savedBytes,
            removedSensitiveTagCount: removedSensitiveTagCount
        )
    }

    // MARK: - Demo Image Generator

    /// Deterministically generates a valid 1600×1200 JPEG carrying real embedded GPS coordinates,
    /// camera model, and capture timestamp metadata for `--demo` mode and tests.
    public static func makeDemoImageWithGPS() -> Data {
        cachedDemoImageData
    }

    private static func buildDemoImageWithGPS() -> Data {
        let width = 1600
        let height = 1200
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            return Data()
        }

        // Draw an atmospheric dusk horizon gradient so JPEG compression exhibits realistic savings.
        let colors = [
            CGColor(red: 0.12, green: 0.22, blue: 0.44, alpha: 1.0),
            CGColor(red: 0.34, green: 0.49, blue: 0.72, alpha: 1.0),
            CGColor(red: 0.89, green: 0.64, blue: 0.46, alpha: 1.0),
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.55, 1.0]) {
            context.drawLinearGradient(
                gradient,
                start: CGPoint(x: 0, y: CGFloat(height)),
                end: CGPoint(x: 0, y: 0),
                options: []
            )
        }

        // Draw subtle coastal ridge + bridge towers for detail texture.
        context.setFillColor(CGColor(red: 0.08, green: 0.12, blue: 0.20, alpha: 0.78))
        context.move(to: CGPoint(x: 0, y: 0))
        context.addLine(to: CGPoint(x: 0, y: 310))
        context.addCurve(
            to: CGPoint(x: 1600, y: 260),
            control1: CGPoint(x: 480, y: 430),
            control2: CGPoint(x: 1080, y: 180)
        )
        context.addLine(to: CGPoint(x: 1600, y: 0))
        context.closePath()
        context.fillPath()

        context.setFillColor(CGColor(red: 0.96, green: 0.76, blue: 0.42, alpha: 0.88))
        context.fillEllipse(in: CGRect(x: 1120, y: 690, width: 150, height: 150))

        guard let cgImage = context.makeImage() else {
            return Data()
        }

        let outData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            outData as CFMutableData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return Data()
        }

        let gpsDict: [CFString: Any] = [
            kCGImagePropertyGPSLatitude: 37.7749,
            kCGImagePropertyGPSLatitudeRef: "N",
            kCGImagePropertyGPSLongitude: 122.4194,
            kCGImagePropertyGPSLongitudeRef: "W",
            kCGImagePropertyGPSAltitude: 16.4,
            kCGImagePropertyGPSAltitudeRef: 0,
        ]
        let tiffDict: [CFString: Any] = [
            kCGImagePropertyTIFFMake: "Apple",
            kCGImagePropertyTIFFModel: "iPhone 15 Pro",
            kCGImagePropertyTIFFSoftware: "18.2",
            kCGImagePropertyTIFFDateTime: "2026:12:28 16:42:10",
            kCGImagePropertyTIFFOrientation: 1,
        ]
        let exifDict: [CFString: Any] = [
            kCGImagePropertyExifDateTimeOriginal: "2026:12:28 16:42:10",
            kCGImagePropertyExifDateTimeDigitized: "2026:12:28 16:42:10",
            kCGImagePropertyExifLensModel: "iPhone 15 Pro back triple camera 6.765mm f/1.78",
            kCGImagePropertyExifFNumber: 1.78,
            kCGImagePropertyExifISOSpeedRatings: [64],
            kCGImagePropertyExifFocalLength: 6.765,
        ]
        let iptcDict: [CFString: Any] = [
            kCGImagePropertyIPTCCity: "San Francisco",
            kCGImagePropertyIPTCProvinceState: "CA",
        ]

        let props: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.94,
            kCGImagePropertyGPSDictionary: gpsDict,
            kCGImagePropertyTIFFDictionary: tiffDict,
            kCGImagePropertyExifDictionary: exifDict,
            kCGImagePropertyIPTCDictionary: iptcDict,
        ]

        CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            return Data()
        }
        return outData as Data
    }

    // MARK: - Private Helpers

    private static func isSupportedImageType(identifier: String, filename: String) -> Bool {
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

    private static func formatGpsSummary(from gpsDict: [CFString: Any]?) -> String? {
        guard let gpsDict,
              let latNum = gpsDict[kCGImagePropertyGPSLatitude] as? NSNumber,
              let lonNum = gpsDict[kCGImagePropertyGPSLongitude] as? NSNumber else {
            return nil
        }
        var lat = latNum.doubleValue
        var lon = lonNum.doubleValue
        if let latRef = (gpsDict[kCGImagePropertyGPSLatitudeRef] as? String)?.uppercased(), latRef == "S" {
            lat = -abs(lat)
        }
        if let lonRef = (gpsDict[kCGImagePropertyGPSLongitudeRef] as? String)?.uppercased(), lonRef == "W" {
            lon = -abs(lon)
        }
        return String(format: "%.2f°, %.2f°", locale: Locale(identifier: "en_US_POSIX"), lat, lon)
    }

    private static func extractCameraModel(
        tiffDict: [CFString: Any]?,
        exifDict: [CFString: Any]?
    ) -> String? {
        let make = (tiffDict?[kCGImagePropertyTIFFMake] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let model = (tiffDict?[kCGImagePropertyTIFFModel] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !model.isEmpty {
            if !make.isEmpty, !model.lowercased().hasPrefix(make.lowercased()) {
                return "\(make) \(model)"
            }
            return model
        }
        if !make.isEmpty {
            return make
        }
        if let lens = (exifDict?[kCGImagePropertyExifLensModel] as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !lens.isEmpty {
            return lens
        }
        return nil
    }

    private static func extractCaptureTimestamp(
        exifDict: [CFString: Any]?,
        tiffDict: [CFString: Any]?
    ) -> String? {
        let candidates = [
            exifDict?[kCGImagePropertyExifDateTimeOriginal] as? String,
            exifDict?[kCGImagePropertyExifDateTimeDigitized] as? String,
            tiffDict?[kCGImagePropertyTIFFDateTime] as? String,
        ]
        for candidate in candidates {
            if let trimmed = candidate?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
                return trimmed
            }
        }
        return nil
    }

    private static func countSensitiveKeys(in dict: [CFString: Any]?, ignoring: Set<String>) -> Int {
        guard let dict else { return 0 }
        var count = 0
        for key in dict.keys where !ignoring.contains(key as String) {
            count += 1
        }
        return count
    }

    private static func countNonStructuralXmpTags(in source: CGImageSource) -> Int {
        guard let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil),
              let tags = CGImageMetadataCopyTags(metadata) as? [CGImageMetadataTag] else {
            return 0
        }
        var count = 0
        for tag in tags {
            if let prefix = CGImageMetadataTagCopyPrefix(tag) as String? {
                let lower = prefix.lowercased()
                if lower == "tiff" || lower == "exif" {
                    continue
                }
            }
            count += 1
        }
        return count
    }

    private static func hasAlphaChannel(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .first, .last, .premultipliedFirst, .premultipliedLast, .alphaOnly:
            return true
        case .none, .noneSkipFirst, .noneSkipLast:
            return false
        @unknown default:
            return false
        }
    }

    private static func resolveOutputFormat(
        sourceFormatIdentifier: String,
        filename: String,
        contentType: String,
        cgImage: CGImage,
        options: ImagePrivacyOptions
    ) -> (UTType, String, String) {
        let isPng = sourceFormatIdentifier == UTType.png.identifier
        if isPng && (hasAlphaChannel(cgImage) || options.preset == .original) {
            let pngName = ImagePrivacyHelper.replacingExtension(of: filename, with: "png")
            return (.png, pngName, "image/png")
        }

        let ext = (filename as NSString).pathExtension.lowercased()
        let outFilename: String
        if ext == "jpg" || ext == "jpeg" {
            outFilename = filename
        } else {
            outFilename = ImagePrivacyHelper.replacingExtension(of: filename, with: "jpg")
        }
        return (.jpeg, outFilename, "image/jpeg")
    }

    private static func buildDestinationProperties(
        source: CGImageSource,
        destType: UTType,
        pixelWidth: Int,
        pixelHeight: Int,
        options: ImagePrivacyOptions
    ) -> [CFString: Any] {
        var destProps: [CFString: Any] = [:]

        if destType == .jpeg {
            destProps[kCGImageDestinationLossyCompressionQuality] = ImagePrivacyOptions.clampedQuality(options.jpegQuality)
        }

        if options.stripExifAndDevice {
            // `cgImage` is a decoded bitmap with no source metadata; omit all EXIF/GPS/TIFF/IPTC/Maker dicts.
            return destProps
        }

        // Preserve non-GPS metadata when stripExifAndDevice == false.
        if let sourceProps = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            for (key, value) in sourceProps {
                if options.stripGps && key == kCGImagePropertyGPSDictionary {
                    continue
                }
                destProps[key] = value
            }
        }

        if options.stripGps {
            destProps.removeValue(forKey: kCGImagePropertyGPSDictionary)
        }

        destProps[kCGImagePropertyOrientation] = 1
        destProps[kCGImagePropertyPixelWidth] = pixelWidth
        destProps[kCGImagePropertyPixelHeight] = pixelHeight

        if var tiff = destProps[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            destProps[kCGImagePropertyTIFFDictionary] = tiff
        }
        if var exif = destProps[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = pixelWidth
            exif[kCGImagePropertyExifPixelYDimension] = pixelHeight
            destProps[kCGImagePropertyExifDictionary] = exif
        }

        if destType == .jpeg {
            destProps[kCGImageDestinationLossyCompressionQuality] = ImagePrivacyOptions.clampedQuality(options.jpegQuality)
        }

        return destProps
    }
}
