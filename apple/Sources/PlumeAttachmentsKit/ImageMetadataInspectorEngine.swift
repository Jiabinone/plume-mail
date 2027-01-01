import CoreGraphics
import Foundation
import PlumeModels
import ImageIO
import UniformTypeIdentifiers

/// Pure Apple `ImageIO` / `CoreGraphics` engine for inspecting incoming image EXIF, GPS,
/// camera/lens serials, IPTC/XMP tags, and exporting verified privacy-scrubbed copies.
public enum ImageMetadataInspectorEngine: Sendable {
    private static let supportedExtensions: Set<String> = [
        "jpg", "jpeg", "png", "heic", "heif", "tif", "tiff", "webp", "gif",
    ]
    private static let cachedDemoPhotoData: Data = buildDemoPhotoWithMetadata()

    // MARK: - Attachment Detection

    /// Matches `image/` MIME prefixes (excluding vector SVG) or supported raster image extensions.
    public static func isImageAttachment(filename: String, contentType: String) -> Bool {
        let trimmedName = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        let ext = (trimmedName as NSString).pathExtension.lowercased()
        let mime = contentType.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: ";").first.map(String.init)?.trimmingCharacters(in: .whitespaces).lowercased() ?? ""

        if ext == "svg" || mime == "image/svg+xml" { return false }
        if supportedExtensions.contains(ext) { return true }
        return mime.hasPrefix("image/")
    }

    // MARK: - Inspection

    /// Parses image metadata via `ImageIO` without decoding the full pixel bitmap.
    public static func inspect(
        data: Data,
        filename: String,
        isDemoSample: Bool = false
    ) -> ImageMetadataInspectionReport? {
        guard !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let formatIdentifier = CGImageSourceGetType(source) as String?,
              isSupportedSourceType(formatIdentifier, filename: filename),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return nil
        }

        let rawWidth = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        let rawHeight = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0
        guard rawWidth > 0, rawHeight > 0 else { return nil }

        let tiffDict = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let exifDict = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let gpsDict = props[kCGImagePropertyGPSDictionary] as? [CFString: Any]
        let iptcDict = props[kCGImagePropertyIPTCDictionary] as? [CFString: Any]
        let pngDict = props[kCGImagePropertyPNGDictionary] as? [CFString: Any]

        let orientation = (props[kCGImagePropertyOrientation] as? NSNumber)?.intValue
            ?? (tiffDict?[kCGImagePropertyTIFFOrientation] as? NSNumber)?.intValue ?? 1
        let swapsAxes = (5...8).contains(orientation)
        let visualWidth = swapsAxes ? rawHeight : rawWidth
        let visualHeight = swapsAxes ? rawWidth : rawHeight
        let hasAlpha = (props[kCGImagePropertyHasAlpha] as? Bool) ?? false

        var entries: [ImageMetadataEntry] = []
        var gpsSummary: String?
        var hasSerialNumber = false

        appendGpsEntries(from: gpsDict, into: &entries, gpsSummary: &gpsSummary)
        appendCameraAndLensEntries(
            props: props, tiffDict: tiffDict, exifDict: exifDict,
            into: &entries, hasSerialNumber: &hasSerialNumber
        )
        appendCaptureAndSoftwareEntries(tiffDict: tiffDict, exifDict: exifDict, pngDict: pngDict, into: &entries)
        let xmpTagCount = appendIptcAndXmpEntries(
            source: source, iptcDict: iptcDict, into: &entries, hasSerialNumber: &hasSerialNumber
        )
        appendTechnicalEntries(
            props: props, visualWidth: visualWidth, visualHeight: visualHeight,
            hasAlpha: hasAlpha, orientation: orientation, into: &entries
        )

        let sensitiveCount = entries.filter(\.isSensitive).count
        let hasGps = gpsSummary != nil || !(gpsDict?.isEmpty ?? true)
        let riskLevel: ImageMetadataRiskLevel = (hasGps || hasSerialNumber) ? .high : (sensitiveCount > 0 ? .caution : .clean)

        return ImageMetadataInspectionReport(
            filename: filename, formatIdentifier: formatIdentifier,
            pixelWidth: visualWidth, pixelHeight: visualHeight, byteSize: data.count,
            hasAlpha: hasAlpha, orientation: orientation, gpsDecimalSummary: gpsSummary,
            riskLevel: riskLevel, entries: entries, sensitiveCount: sensitiveCount,
            xmpTagCount: xmpTagCount, isDemoSample: isDemoSample
        )
    }

    // MARK: - Scrubbing

    /// Creates a clean copy stripped according to `options` and re-inspects the output bytes.
    public static func scrub(
        data: Data,
        filename: String,
        contentType: String,
        options: ImageMetadataScrubOptions = ImageMetadataScrubOptions(),
        isDemoSample: Bool = false
    ) -> ImageMetadataScrubResult? {
        guard let before = inspect(data: data, filename: filename, isDemoSample: isDemoSample),
              let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }

        let cgImage: CGImage
        if options.preserveOrientation {
            let maxEdge = max(1, max(before.pixelWidth, before.pixelHeight))
            let thumbOptions: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxEdge,
            ]
            if let rendered = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) {
                cgImage = rendered
            } else if let fallback = CGImageSourceCreateImageAtIndex(source, 0, nil) {
                cgImage = fallback
            } else {
                return nil
            }
        } else if let rawImage = CGImageSourceCreateImageAtIndex(source, 0, nil) {
            cgImage = rawImage
        } else {
            return nil
        }

        let hasAlpha = imageHasAlpha(cgImage) || before.hasAlpha
        let (destType, outFilename, outContentType) = resolveOutputTarget(
            sourceFormatIdentifier: before.formatIdentifier, filename: filename, hasAlpha: hasAlpha
        )

        let outData = NSMutableData()
        let destination: CGImageDestination
        let finalType: UTType
        let finalFilename: String
        let finalContentType: String

        if let primary = CGImageDestinationCreateWithData(outData as CFMutableData, destType.identifier as CFString, 1, nil) {
            destination = primary; finalType = destType; finalFilename = outFilename; finalContentType = outContentType
        } else {
            let fallbackType: UTType = hasAlpha ? .png : .jpeg
            let fallbackExt = hasAlpha ? "png" : "jpg"
            let fallbackMime = hasAlpha ? "image/png" : "image/jpeg"
            guard let fallbackDest = CGImageDestinationCreateWithData(
                outData as CFMutableData, fallbackType.identifier as CFString, 1, nil
            ) else { return nil }
            destination = fallbackDest; finalType = fallbackType
            finalFilename = suggestedCleanFilename(filename, outputExtension: fallbackExt); finalContentType = fallbackMime
        }

        let destProps = buildScrubbedDestinationProperties(
            source: source, destType: finalType,
            pixelWidth: cgImage.width, pixelHeight: cgImage.height, options: options
        )

        if !options.stripIptcAndXmp,
           let sourceMeta = CGImageSourceCopyMetadataAtIndex(source, 0, nil),
           hasCustomXmpTags(sourceMeta) {
            CGImageDestinationAddImageAndMetadata(
                destination, cgImage, filterXmpMetadata(sourceMeta, options: options), destProps as CFDictionary
            )
        } else {
            CGImageDestinationAddImage(destination, cgImage, destProps as CFDictionary)
        }

        guard CGImageDestinationFinalize(destination) else { return nil }

        let encodedData = outData as Data
        guard let after = inspect(data: encodedData, filename: finalFilename, isDemoSample: isDemoSample) else {
            return nil
        }

        return ImageMetadataScrubResult(
            data: encodedData, suggestedFilename: finalFilename, contentType: finalContentType,
            before: before, after: after,
            removedTagCount: max(0, before.sensitiveCount - after.sensitiveCount),
            savedBytes: before.byteSize - after.byteSize
        )
    }

    // MARK: - Markdown Audit Report & Filename

    public static func renderMarkdownReport(
        _ report: ImageMetadataInspectionReport,
        localeCode: String
    ) -> String {
        func l(_ key: String) -> String { ImageMetadataInspectorL10n.string(key, localeCode: localeCode) }
        let sizeStr = AttachmentSizeFormatter.format(bytes: UInt64(max(0, report.byteSize)), localeCode: localeCode)
        var lines: [String] = [
            "# \(l("image_inspector.report.title"))", "",
            "- **\(l("image_inspector.report.file"))**: `\(report.filename)`",
            "- **\(l("image_inspector.report.dimensions"))**: \(report.dimensionsSummary) px",
            "- **\(l("image_inspector.report.format"))**: \(report.formatDisplayName)",
            "- **\(l("image_inspector.report.size"))**: \(sizeStr) (\(report.byteSize) B)",
            "- **\(l("image_inspector.report.risk"))**: \(l("image_inspector.risk.\(report.riskLevel.rawValue)"))",
            "- **\(l("image_inspector.report.gps"))**: \(report.gpsDecimalSummary ?? l("image_inspector.report.gps_none"))",
            "- **\(l("image_inspector.report.sensitive"))**: \(report.sensitiveCount)",
            "- **\(l("image_inspector.report.xmp"))**: \(report.xmpTagCount)", "",
            "## \(l("image_inspector.report.entries_header"))", "",
            "| \(l("image_inspector.report.col_category")) | \(l("image_inspector.report.col_key")) | \(l("image_inspector.report.col_raw")) | \(l("image_inspector.report.col_value")) |",
            "|---|---|---|---|",
        ]
        for entry in report.entries {
            let categoryLabel = l("image_inspector.category.\(entry.category.rawValue)")
            let safeValue = entry.value.replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: " ")
            lines.append("| \(categoryLabel) | \(entry.key) | `\(entry.rawKey)` | \(safeValue) |")
        }
        return lines.joined(separator: "\n")
    }

    public static func suggestedCleanFilename(_ filename: String, outputExtension: String) -> String {
        let trimmed = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        let ext = outputExtension.trimmingCharacters(in: CharacterSet(charactersIn: ". ")).lowercased()
        let finalExt = ext.isEmpty ? "jpg" : ext
        guard !trimmed.isEmpty else { return "image-clean.\(finalExt)" }
        let stem = (trimmed as NSString).deletingPathExtension
        let cleanStem = stem.isEmpty ? "image" : stem
        return cleanStem.lowercased().hasSuffix("-clean") ? "\(cleanStem).\(finalExt)" : "\(cleanStem)-clean.\(finalExt)"
    }

    // MARK: - Demo Photo Generator

    /// Self-contained JPEG generator embedding realistic GPS, iPhone 16 Pro, lens, serial number,
    /// software, timestamps, Artist/Copyright, and IPTC metadata for `--demo` mode and unit tests.
    public static func makeDemoPhotoWithMetadata() -> Data { cachedDemoPhotoData }

    private static func buildDemoPhotoWithMetadata() -> Data {
        let width = 1280, height = 860
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return Data() }

        let colors = [
            CGColor(red: 0.08, green: 0.16, blue: 0.34, alpha: 1.0),
            CGColor(red: 0.28, green: 0.48, blue: 0.68, alpha: 1.0),
            CGColor(red: 0.92, green: 0.68, blue: 0.48, alpha: 1.0),
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 0.55, 1.0]) {
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: CGFloat(height)), end: CGPoint(x: 0, y: 0), options: [])
        }
        context.setFillColor(CGColor(red: 0.06, green: 0.10, blue: 0.18, alpha: 0.82))
        context.move(to: CGPoint(x: 0, y: 0)); context.addLine(to: CGPoint(x: 0, y: 220))
        context.addCurve(to: CGPoint(x: CGFloat(width), y: 190), control1: CGPoint(x: 360, y: 310), control2: CGPoint(x: 860, y: 130))
        context.addLine(to: CGPoint(x: CGFloat(width), y: 0)); context.closePath(); context.fillPath()
        context.setFillColor(CGColor(red: 0.98, green: 0.80, blue: 0.46, alpha: 0.90))
        context.fillEllipse(in: CGRect(x: 920, y: 520, width: 112, height: 112))

        guard let cgImage = context.makeImage() else { return Data() }
        let outData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(outData as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return Data()
        }

        let props: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.94,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 37.7749, kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 122.4194, kCGImagePropertyGPSLongitudeRef: "W",
                kCGImagePropertyGPSAltitude: 16.4, kCGImagePropertyGPSAltitudeRef: 0,
                kCGImagePropertyGPSDateStamp: "2026:12:28", kCGImagePropertyGPSTimeStamp: "23:42:10",
            ] as [CFString: Any],
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "Apple", kCGImagePropertyTIFFModel: "iPhone 16 Pro",
                kCGImagePropertyTIFFSoftware: "iOS 18.2 (22C152)", kCGImagePropertyTIFFDateTime: "2026:12:28 15:42:10",
                kCGImagePropertyTIFFArtist: "Alex Rivera", kCGImagePropertyTIFFCopyright: "© 2026 Alex Rivera Studio",
                kCGImagePropertyTIFFOrientation: 1,
            ] as [CFString: Any],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2026:12:28 15:42:10",
                kCGImagePropertyExifDateTimeDigitized: "2026:12:28 15:42:10",
                kCGImagePropertyExifOffsetTimeOriginal: "-08:00",
                kCGImagePropertyExifLensMake: "Apple",
                kCGImagePropertyExifLensModel: "iPhone 16 Pro back triple camera 6.765mm f/1.78",
                kCGImagePropertyExifBodySerialNumber: "SN-PLUME-16P-9942",
                kCGImagePropertyExifLensSerialNumber: "LN-7721-PRO",
                kCGImagePropertyExifFNumber: 1.78, kCGImagePropertyExifExposureTime: 0.004,
                kCGImagePropertyExifISOSpeedRatings: [80], kCGImagePropertyExifFocalLength: 6.765,
            ] as [CFString: Any],
            kCGImagePropertyIPTCDictionary: [
                kCGImagePropertyIPTCByline: "Alex Rivera", kCGImagePropertyIPTCCity: "San Francisco",
                kCGImagePropertyIPTCProvinceState: "CA", kCGImagePropertyIPTCCountryPrimaryLocationName: "United States",
                kCGImagePropertyIPTCKeywords: ["Bridge", "Site Survey", "Confidential"],
            ] as [CFString: Any],
        ]
        CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
        return CGImageDestinationFinalize(dest) ? (outData as Data) : Data()
    }

    // MARK: - Private Parsing Helpers

    private static func isSupportedSourceType(_ identifier: String, filename: String) -> Bool {
        if let utType = UTType(identifier) {
            if utType == .svg { return false }
            if utType.conforms(to: .image) { return true }
        }
        return supportedExtensions.contains((filename as NSString).pathExtension.lowercased())
    }

    private static func appendGpsEntries(
        from gpsDict: [CFString: Any]?,
        into entries: inout [ImageMetadataEntry],
        gpsSummary: inout String?
    ) {
        guard let gpsDict, !gpsDict.isEmpty else { return }
        if let latNum = gpsDict[kCGImagePropertyGPSLatitude] as? NSNumber,
           let lonNum = gpsDict[kCGImagePropertyGPSLongitude] as? NSNumber {
            var lat = latNum.doubleValue, lon = lonNum.doubleValue
            let latRef = (gpsDict[kCGImagePropertyGPSLatitudeRef] as? String)?.uppercased() ?? (lat >= 0 ? "N" : "S")
            let lonRef = (gpsDict[kCGImagePropertyGPSLongitudeRef] as? String)?.uppercased() ?? (lon >= 0 ? "E" : "W")
            lat = latRef == "S" ? -abs(lat) : abs(lat)
            lon = lonRef == "W" ? -abs(lon) : abs(lon)
            let decimal = String(format: "%.4f°, %.4f°", locale: Locale(identifier: "en_US_POSIX"), lat, lon)
            gpsSummary = decimal
            let cardinal = String(format: "%.4f° %@, %.4f° %@", locale: Locale(identifier: "en_US_POSIX"), abs(lat), latRef, abs(lon), lonRef)
            entries.append(ImageMetadataEntry(
                category: .locationGps, key: "GPS Coordinates", rawKey: "GPS.Latitude/Longitude",
                value: "\(decimal) (\(cardinal))", isSensitive: true, scrubScope: .gps
            ))
        }
        if let altNum = gpsDict[kCGImagePropertyGPSAltitude] as? NSNumber {
            let altRef = (gpsDict[kCGImagePropertyGPSAltitudeRef] as? NSNumber)?.intValue ?? 0
            let signedAlt = altRef == 1 ? -abs(altNum.doubleValue) : altNum.doubleValue
            let altStr = String(format: "%.1f m", locale: Locale(identifier: "en_US_POSIX"), signedAlt)
            entries.append(ImageMetadataEntry(
                category: .locationGps, key: "GPS Altitude", rawKey: "GPS.Altitude",
                value: altStr, isSensitive: true, scrubScope: .gps
            ))
        }
        let extraKeys: [(CFString, String, String)] = [
            (kCGImagePropertyGPSDateStamp, "GPS Date", "GPS.DateStamp"),
            (kCGImagePropertyGPSTimeStamp, "GPS Time", "GPS.TimeStamp"),
            (kCGImagePropertyGPSImgDirection, "Compass Bearing", "GPS.ImgDirection"),
            (kCGImagePropertyGPSSpeed, "GPS Speed", "GPS.Speed"),
            (kCGImagePropertyGPSHPositioningError, "Horizontal Accuracy", "GPS.HPositioningError"),
        ]
        for (cfKey, label, raw) in extraKeys {
            if let text = stringifyValue(gpsDict[cfKey]) {
                entries.append(ImageMetadataEntry(
                    category: .locationGps, key: label, rawKey: raw, value: text, isSensitive: true, scrubScope: .gps
                ))
            }
        }
    }

    private static func appendCameraAndLensEntries(
        props: [CFString: Any],
        tiffDict: [CFString: Any]?,
        exifDict: [CFString: Any]?,
        into entries: inout [ImageMetadataEntry],
        hasSerialNumber: inout Bool
    ) {
        for (cfKey, label, raw) in [
            (kCGImagePropertyTIFFMake, "Camera Make", "TIFF.Make"),
            (kCGImagePropertyTIFFModel, "Camera Model", "TIFF.Model"),
        ] {
            if let text = stringifyValue(tiffDict?[cfKey]) {
                entries.append(ImageMetadataEntry(
                    category: .cameraLens, key: label, rawKey: raw, value: text, isSensitive: true, scrubScope: .cameraAndSerial
                ))
            }
        }
        let exifFields: [(CFString, String, String, Bool)] = [
            (kCGImagePropertyExifLensMake, "Lens Make", "Exif.LensMake", false),
            (kCGImagePropertyExifLensModel, "Lens Model", "Exif.LensModel", false),
            (kCGImagePropertyExifBodySerialNumber, "Body Serial Number", "Exif.BodySerialNumber", true),
            (kCGImagePropertyExifLensSerialNumber, "Lens Serial Number", "Exif.LensSerialNumber", true),
            (kCGImagePropertyExifCameraOwnerName, "Camera Owner", "Exif.CameraOwnerName", false),
            (kCGImagePropertyExifFNumber, "Aperture", "Exif.FNumber", false),
            (kCGImagePropertyExifExposureTime, "Exposure Time", "Exif.ExposureTime", false),
            (kCGImagePropertyExifISOSpeedRatings, "ISO", "Exif.ISOSpeedRatings", false),
            (kCGImagePropertyExifFocalLength, "Focal Length", "Exif.FocalLength", false),
            (kCGImagePropertyExifFocalLenIn35mmFilm, "35mm Focal Length", "Exif.FocalLenIn35mmFilm", false),
        ]
        for (cfKey, label, raw, isSerial) in exifFields {
            if let text = formatExifValue(cfKey: cfKey, raw: exifDict?[cfKey]) {
                if isSerial { hasSerialNumber = true }
                entries.append(ImageMetadataEntry(
                    category: .cameraLens, key: label, rawKey: raw, value: text, isSensitive: true, scrubScope: .cameraAndSerial
                ))
            }
        }
        for (cfKey, label) in [
            (kCGImagePropertyMakerAppleDictionary, "MakerApple"),
            (kCGImagePropertyMakerNikonDictionary, "MakerNikon"),
            (kCGImagePropertyMakerCanonDictionary, "MakerCanon"),
        ] {
            if let dict = props[cfKey] as? [CFString: Any], !dict.isEmpty {
                entries.append(ImageMetadataEntry(
                    category: .cameraLens, key: "\(label) MakerNotes", rawKey: label,
                    value: "\(dict.count) internal tags", isSensitive: true, scrubScope: .cameraAndSerial
                ))
            }
        }
    }

    private static func appendCaptureAndSoftwareEntries(
        tiffDict: [CFString: Any]?,
        exifDict: [CFString: Any]?,
        pngDict: [CFString: Any]?,
        into entries: inout [ImageMetadataEntry]
    ) {
        let fields: [(String?, String, String, ImageMetadataScrubScope)] = [
            (stringifyValue(exifDict?[kCGImagePropertyExifDateTimeOriginal]), "Date Taken (Original)", "Exif.DateTimeOriginal", .timestamps),
            (stringifyValue(exifDict?[kCGImagePropertyExifDateTimeDigitized]), "Date Digitized", "Exif.DateTimeDigitized", .timestamps),
            (stringifyValue(exifDict?[kCGImagePropertyExifOffsetTimeOriginal]), "Timezone Offset", "Exif.OffsetTimeOriginal", .timestamps),
            (stringifyValue(tiffDict?[kCGImagePropertyTIFFDateTime]), "File Modified Time", "TIFF.DateTime", .timestamps),
            (stringifyValue(pngDict?[kCGImagePropertyPNGCreationTime]), "PNG Creation Time", "PNG.CreationTime", .timestamps),
            (stringifyValue(tiffDict?[kCGImagePropertyTIFFSoftware]), "Software / OS", "TIFF.Software", .cameraAndSerial),
            (stringifyValue(tiffDict?[kCGImagePropertyTIFFHostComputer]), "Host Computer", "TIFF.HostComputer", .cameraAndSerial),
            (stringifyValue(pngDict?[kCGImagePropertyPNGSoftware]), "PNG Software", "PNG.Software", .cameraAndSerial),
            (stringifyValue(tiffDict?[kCGImagePropertyTIFFArtist]), "Artist / Author", "TIFF.Artist", .iptcAndXmp),
            (stringifyValue(tiffDict?[kCGImagePropertyTIFFCopyright]), "Copyright", "TIFF.Copyright", .iptcAndXmp),
            (stringifyValue(tiffDict?[kCGImagePropertyTIFFImageDescription]), "Image Description", "TIFF.ImageDescription", .iptcAndXmp),
            (stringifyValue(exifDict?[kCGImagePropertyExifUserComment]), "EXIF User Comment", "Exif.UserComment", .iptcAndXmp),
            (stringifyValue(pngDict?[kCGImagePropertyPNGAuthor]), "PNG Author", "PNG.Author", .iptcAndXmp),
            (stringifyValue(pngDict?[kCGImagePropertyPNGCopyright]), "PNG Copyright", "PNG.Copyright", .iptcAndXmp),
            (stringifyValue(pngDict?[kCGImagePropertyPNGDescription]), "PNG Description", "PNG.Description", .iptcAndXmp),
        ]
        for (value, label, raw, scope) in fields {
            if let value {
                entries.append(ImageMetadataEntry(
                    category: .captureSoftware, key: label, rawKey: raw, value: value, isSensitive: true, scrubScope: scope
                ))
            }
        }
    }

    private static func appendIptcAndXmpEntries(
        source: CGImageSource,
        iptcDict: [CFString: Any]?,
        into entries: inout [ImageMetadataEntry],
        hasSerialNumber: inout Bool
    ) -> Int {
        if let iptcDict {
            for keyName in iptcDict.keys.map({ $0 as String }).sorted() {
                if let val = stringifyValue(iptcDict[keyName as CFString]) {
                    entries.append(ImageMetadataEntry(
                        category: .iptcXmp, key: "IPTC \(keyName)", rawKey: "IPTC.\(keyName)",
                        value: val, isSensitive: true, scrubScope: .iptcAndXmp
                    ))
                }
            }
        }
        guard let metadata = CGImageSourceCopyMetadataAtIndex(source, 0, nil),
              let tags = CGImageMetadataCopyTags(metadata) as? [CGImageMetadataTag] else { return 0 }

        var xmpCount = 0
        for tag in tags {
            let prefix = (CGImageMetadataTagCopyPrefix(tag) as String?) ?? "xmp"
            let name = (CGImageMetadataTagCopyName(tag) as String?) ?? ""
            let lowerPrefix = prefix.lowercased()
            if lowerPrefix == "tiff" || lowerPrefix == "exif" { continue }
            guard let val = stringifyValue(CGImageMetadataTagCopyValue(tag)) else { continue }
            xmpCount += 1
            if name.lowercased().contains("serial") { hasSerialNumber = true }
            entries.append(ImageMetadataEntry(
                category: .iptcXmp, key: "XMP \(prefix):\(name)", rawKey: "XMP.\(prefix):\(name)",
                value: val, isSensitive: true, scrubScope: .iptcAndXmp
            ))
        }
        return xmpCount
    }

    private static func appendTechnicalEntries(
        props: [CFString: Any],
        visualWidth: Int,
        visualHeight: Int,
        hasAlpha: Bool,
        orientation: Int,
        into entries: inout [ImageMetadataEntry]
    ) {
        var techPairs: [(String, String, String)] = [
            ("Pixel Dimensions", "PixelWidth/Height", "\(visualWidth) × \(visualHeight) px")
        ]
        if let colorModel = stringifyValue(props[kCGImagePropertyColorModel]) { techPairs.append(("Color Model", "ColorModel", colorModel)) }
        if let profile = stringifyValue(props[kCGImagePropertyProfileName]) { techPairs.append(("Color Profile", "ProfileName", profile)) }
        if let depth = (props[kCGImagePropertyDepth] as? NSNumber)?.intValue { techPairs.append(("Bit Depth", "Depth", "\(depth)-bit")) }
        if let dpiW = (props[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue,
           let dpiH = (props[kCGImagePropertyDPIHeight] as? NSNumber)?.doubleValue {
            techPairs.append(("Resolution (DPI)", "DPIWidth/Height", "\(Int(dpiW.rounded())) × \(Int(dpiH.rounded())) dpi"))
        }
        techPairs.append(("Alpha Channel", "HasAlpha", hasAlpha ? "Yes" : "No"))
        techPairs.append(("EXIF Orientation", "Orientation", "\(orientation)"))
        for (key, raw, value) in techPairs {
            entries.append(ImageMetadataEntry(
                category: .technicalColor, key: key, rawKey: raw, value: value, isSensitive: false, scrubScope: .nonSensitive
            ))
        }
    }

    // MARK: - Private Scrubbing Helpers

    private static func imageHasAlpha(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .first, .last, .premultipliedFirst, .premultipliedLast, .alphaOnly: return true
        case .none, .noneSkipFirst, .noneSkipLast: return false
        @unknown default: return false
        }
    }

    private static func resolveOutputTarget(
        sourceFormatIdentifier: String,
        filename: String,
        hasAlpha: Bool
    ) -> (UTType, String, String) {
        let lower = sourceFormatIdentifier.lowercased()
        if lower == UTType.png.identifier.lowercased() {
            return (.png, suggestedCleanFilename(filename, outputExtension: "png"), "image/png")
        }
        if lower == UTType.tiff.identifier.lowercased() {
            return (.tiff, suggestedCleanFilename(filename, outputExtension: "tiff"), "image/tiff")
        }
        if lower == UTType.heic.identifier.lowercased() || lower == UTType.heif.identifier.lowercased() {
            return (.heic, suggestedCleanFilename(filename, outputExtension: "heic"), "image/heic")
        }
        if lower == UTType.jpeg.identifier.lowercased() {
            let ext = (filename as NSString).pathExtension.lowercased() == "jpeg" ? "jpeg" : "jpg"
            return (.jpeg, suggestedCleanFilename(filename, outputExtension: ext), "image/jpeg")
        }
        return hasAlpha
            ? (.png, suggestedCleanFilename(filename, outputExtension: "png"), "image/png")
            : (.jpeg, suggestedCleanFilename(filename, outputExtension: "jpg"), "image/jpeg")
    }

    private static func buildScrubbedDestinationProperties(
        source: CGImageSource,
        destType: UTType,
        pixelWidth: Int,
        pixelHeight: Int,
        options: ImageMetadataScrubOptions
    ) -> [CFString: Any] {
        var destProps: [CFString: Any] = [:]
        if destType == .jpeg || destType == .heic {
            destProps[kCGImageDestinationLossyCompressionQuality] = ImageMetadataScrubOptions.clampedQuality(options.outputQuality)
        }
        guard let sourceProps = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else { return destProps }

        for key in [kCGImagePropertyDPIWidth, kCGImagePropertyDPIHeight, kCGImagePropertyColorModel, kCGImagePropertyProfileName] {
            if let val = sourceProps[key] { destProps[key] = val }
        }
        destProps[kCGImagePropertyOrientation] = options.preserveOrientation ? 1 : (sourceProps[kCGImagePropertyOrientation] ?? 1)
        if !options.stripGps, let gps = sourceProps[kCGImagePropertyGPSDictionary] { destProps[kCGImagePropertyGPSDictionary] = gps }
        if !options.stripIptcAndXmp, let iptc = sourceProps[kCGImagePropertyIPTCDictionary] { destProps[kCGImagePropertyIPTCDictionary] = iptc }
        if !options.stripCameraAndSerial {
            for makerKey in [kCGImagePropertyMakerAppleDictionary, kCGImagePropertyMakerNikonDictionary, kCGImagePropertyMakerCanonDictionary] {
                if let maker = sourceProps[makerKey] { destProps[makerKey] = maker }
            }
        }

        if var tiff = sourceProps[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            if options.stripCameraAndSerial {
                [kCGImagePropertyTIFFMake, kCGImagePropertyTIFFModel, kCGImagePropertyTIFFSoftware, kCGImagePropertyTIFFHostComputer]
                    .forEach { tiff.removeValue(forKey: $0) }
            }
            if options.stripTimestamps { tiff.removeValue(forKey: kCGImagePropertyTIFFDateTime) }
            if options.stripIptcAndXmp {
                [kCGImagePropertyTIFFArtist, kCGImagePropertyTIFFCopyright, kCGImagePropertyTIFFImageDescription]
                    .forEach { tiff.removeValue(forKey: $0) }
            }
            if options.preserveOrientation { tiff.removeValue(forKey: kCGImagePropertyTIFFOrientation) }
            if !tiff.isEmpty { destProps[kCGImagePropertyTIFFDictionary] = tiff }
        }

        if var exif = sourceProps[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            if options.stripTimestamps {
                [kCGImagePropertyExifDateTimeOriginal, kCGImagePropertyExifDateTimeDigitized, kCGImagePropertyExifOffsetTime,
                 kCGImagePropertyExifOffsetTimeOriginal, kCGImagePropertyExifOffsetTimeDigitized, kCGImagePropertyExifSubsecTime,
                 kCGImagePropertyExifSubsecTimeOriginal, kCGImagePropertyExifSubsecTimeDigitized].forEach { exif.removeValue(forKey: $0) }
            }
            if options.stripIptcAndXmp { exif.removeValue(forKey: kCGImagePropertyExifUserComment) }
            if options.stripCameraAndSerial {
                [kCGImagePropertyExifCameraOwnerName, kCGImagePropertyExifBodySerialNumber, kCGImagePropertyExifLensMake,
                 kCGImagePropertyExifLensModel, kCGImagePropertyExifLensSerialNumber, kCGImagePropertyExifLensSpecification,
                 kCGImagePropertyExifFNumber, kCGImagePropertyExifExposureTime, kCGImagePropertyExifISOSpeedRatings,
                 kCGImagePropertyExifFocalLength, kCGImagePropertyExifFocalLenIn35mmFilm, kCGImagePropertyExifFlash,
                 kCGImagePropertyExifWhiteBalance, kCGImagePropertyExifExposureBiasValue, kCGImagePropertyExifMeteringMode,
                 kCGImagePropertyExifExposureProgram, kCGImagePropertyExifShutterSpeedValue, kCGImagePropertyExifApertureValue]
                    .forEach { exif.removeValue(forKey: $0) }
            }
            let nonStructural: Set<CFString> = [
                kCGImagePropertyExifPixelXDimension, kCGImagePropertyExifPixelYDimension,
                kCGImagePropertyExifColorSpace, kCGImagePropertyExifComponentsConfiguration,
                kCGImagePropertyExifVersion, kCGImagePropertyExifFlashPixVersion,
            ]
            if exif.keys.contains(where: { !nonStructural.contains($0) }) {
                exif[kCGImagePropertyExifPixelXDimension] = pixelWidth
                exif[kCGImagePropertyExifPixelYDimension] = pixelHeight
                destProps[kCGImagePropertyExifDictionary] = exif
            }
        }

        if var png = sourceProps[kCGImagePropertyPNGDictionary] as? [CFString: Any] {
            if options.stripCameraAndSerial { png.removeValue(forKey: kCGImagePropertyPNGSoftware) }
            if options.stripTimestamps { png.removeValue(forKey: kCGImagePropertyPNGCreationTime) }
            if options.stripIptcAndXmp {
                [kCGImagePropertyPNGAuthor, kCGImagePropertyPNGCopyright, kCGImagePropertyPNGDescription,
                 kCGImagePropertyPNGComment, kCGImagePropertyPNGTitle, kCGImagePropertyPNGDisclaimer,
                 kCGImagePropertyPNGWarning, kCGImagePropertyPNGSource].forEach { png.removeValue(forKey: $0) }
            }
            if !png.isEmpty { destProps[kCGImagePropertyPNGDictionary] = png }
        }
        return destProps
    }

    private static func hasCustomXmpTags(_ metadata: CGImageMetadata) -> Bool {
        guard let tags = CGImageMetadataCopyTags(metadata) as? [CGImageMetadataTag] else { return false }
        return tags.contains { tag in
            let prefix = ((CGImageMetadataTagCopyPrefix(tag) as String?) ?? "").lowercased()
            return prefix != "tiff" && prefix != "exif" && prefix != "iptc4xmpcore"
        }
    }

    private static func filterXmpMetadata(_ metadata: CGImageMetadata, options: ImageMetadataScrubOptions) -> CGImageMetadata {
        guard let mutable = CGImageMetadataCreateMutableCopy(metadata),
              let tags = CGImageMetadataCopyTags(mutable) as? [CGImageMetadataTag] else { return metadata }
        for tag in tags {
            let rawPrefix = (CGImageMetadataTagCopyPrefix(tag) as String?) ?? ""
            let rawName = (CGImageMetadataTagCopyName(tag) as String?) ?? ""
            let lowerPrefix = rawPrefix.lowercased()
            let lowerName = rawName.lowercased()
            let isGps = lowerName.contains("gps") || lowerPrefix == "gps"
            let isTimestamp = lowerName.contains("date") || lowerName.contains("time") || lowerName.contains("offset")
            let isCamera = !isGps && !isTimestamp && (
                lowerName.contains("serial") || lowerName.contains("lens") || lowerName.contains("model")
                || lowerName.contains("make") || lowerName.contains("software") || lowerName.contains("creatortool")
                || lowerName.contains("fnumber") || lowerName.contains("focal") || lowerName.contains("exposure") || lowerName.contains("iso")
            )
            let remove = (options.stripGps && isGps)
                || (options.stripTimestamps && isTimestamp)
                || (options.stripCameraAndSerial && isCamera)
            if remove, !rawName.isEmpty {
                let path = rawPrefix.isEmpty ? rawName : "\(rawPrefix):\(rawName)"
                CGImageMetadataRemoveTagWithPath(mutable, nil, path as CFString)
            }
        }
        return mutable
    }

    private static func formatExifValue(cfKey: CFString, raw: Any?) -> String? {
        guard let raw else { return nil }
        if cfKey == kCGImagePropertyExifFNumber, let n = raw as? NSNumber {
            return String(format: "f/%.2g", locale: Locale(identifier: "en_US_POSIX"), n.doubleValue)
        }
        if cfKey == kCGImagePropertyExifFocalLength, let n = raw as? NSNumber {
            return String(format: "%.2f mm", locale: Locale(identifier: "en_US_POSIX"), n.doubleValue)
        }
        if cfKey == kCGImagePropertyExifExposureTime, let n = raw as? NSNumber {
            let val = n.doubleValue
            return (val > 0 && val < 1) ? "1/\(Int((1.0 / val).rounded())) s" : "\(val) s"
        }
        return stringifyValue(raw)
    }

    private static func stringifyValue(_ raw: Any?) -> String? {
        guard let raw else { return nil }
        if let str = raw as? String {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let num = raw as? NSNumber { return num.stringValue }
        if let arr = raw as? [Any] {
            let parts = arr.compactMap { stringifyValue($0) }
            return parts.isEmpty ? nil : parts.joined(separator: ", ")
        }
        return nil
    }
}
