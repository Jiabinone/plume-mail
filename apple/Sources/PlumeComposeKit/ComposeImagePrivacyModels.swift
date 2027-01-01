import Foundation
import PlumeModels

/// Target maximum-edge resize and compression presets for outbound compose images.
public enum ImageCompressionPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case original
    case balanced1600
    case compact1024
    case small800

    public var id: String { rawValue }

    /// Maximum pixel dimension for the longest image edge, or `nil` when keeping original dimensions.
    public var maxEdgePixels: Int? {
        switch self {
        case .original: return nil
        case .balanced1600: return 1600
        case .compact1024: return 1024
        case .small800: return 800
        }
    }

    /// Recommended default JPEG compression quality for this preset.
    public var defaultQuality: Double {
        switch self {
        case .original: return 0.92
        case .balanced1600: return 0.82
        case .compact1024: return 0.76
        case .small800: return 0.70
        }
    }

    public func localizedShortLabel(localeCode: String) -> String {
        ComposeImagePrivacyL10n.string("image_privacy.preset.\(rawValue).short", localeCode: localeCode)
    }

    public func localizedTitle(localeCode: String) -> String {
        ComposeImagePrivacyL10n.string("image_privacy.preset.\(rawValue).title", localeCode: localeCode)
    }
}

/// Configuration controlling metadata stripping and compression behavior.
public struct ImagePrivacyOptions: Codable, Sendable, Equatable, Hashable {
    public var stripGps: Bool
    public var stripExifAndDevice: Bool
    public var preset: ImageCompressionPreset
    public var jpegQuality: Double

    public init(
        stripGps: Bool = true,
        stripExifAndDevice: Bool = true,
        preset: ImageCompressionPreset = .balanced1600,
        jpegQuality: Double = 0.82
    ) {
        self.stripGps = stripGps
        self.stripExifAndDevice = stripExifAndDevice
        self.preset = preset
        self.jpegQuality = Self.clampedQuality(jpegQuality)
    }

    public static func clampedQuality(_ value: Double) -> Double {
        guard value.isFinite else { return 0.82 }
        return min(1.0, max(0.35, value))
    }
}

/// Inspection snapshot of an image attachment's dimensions, format, and sensitive metadata.
public struct ImagePrivacyMetadataSummary: Sendable, Equatable, Hashable {
    public let isSupportedImage: Bool
    public let formatIdentifier: String
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let byteSize: Int
    public let hasGps: Bool
    public let gpsSummary: String?
    public let cameraModel: String?
    public let captureTimestamp: String?
    public let sensitiveTagCount: Int
    public let isAlreadyCleaned: Bool

    public init(
        isSupportedImage: Bool,
        formatIdentifier: String,
        pixelWidth: Int,
        pixelHeight: Int,
        byteSize: Int,
        hasGps: Bool,
        gpsSummary: String?,
        cameraModel: String?,
        captureTimestamp: String?,
        sensitiveTagCount: Int,
        isAlreadyCleaned: Bool
    ) {
        self.isSupportedImage = isSupportedImage
        self.formatIdentifier = formatIdentifier
        self.pixelWidth = max(0, pixelWidth)
        self.pixelHeight = max(0, pixelHeight)
        self.byteSize = max(0, byteSize)
        self.hasGps = hasGps
        self.gpsSummary = gpsSummary
        self.cameraModel = cameraModel
        self.captureTimestamp = captureTimestamp
        self.sensitiveTagCount = max(0, sensitiveTagCount)
        self.isAlreadyCleaned = isAlreadyCleaned
    }

    public var dimensionsLabel: String {
        guard pixelWidth > 0, pixelHeight > 0 else { return "—" }
        return "\(pixelWidth)×\(pixelHeight)"
    }

    public var hasSensitiveMetadata: Bool {
        hasGps || sensitiveTagCount > 0 || cameraModel != nil || captureTimestamp != nil
    }

    public static func unsupported(byteSize: Int) -> ImagePrivacyMetadataSummary {
        ImagePrivacyMetadataSummary(
            isSupportedImage: false,
            formatIdentifier: "",
            pixelWidth: 0,
            pixelHeight: 0,
            byteSize: byteSize,
            hasGps: false,
            gpsSummary: nil,
            cameraModel: nil,
            captureTimestamp: nil,
            sensitiveTagCount: 0,
            isAlreadyCleaned: true
        )
    }
}

/// Output of a local metadata scrub and smart resize/compression pass.
public struct ImageOptimizationResult: Sendable, Equatable {
    public let data: Data
    public let filename: String
    public let contentType: String
    public let before: ImagePrivacyMetadataSummary
    public let after: ImagePrivacyMetadataSummary
    public let savedBytes: Int
    public let removedSensitiveTagCount: Int

    public init(
        data: Data,
        filename: String,
        contentType: String,
        before: ImagePrivacyMetadataSummary,
        after: ImagePrivacyMetadataSummary,
        savedBytes: Int,
        removedSensitiveTagCount: Int
    ) {
        self.data = data
        self.filename = filename
        self.contentType = contentType
        self.before = before
        self.after = after
        self.savedBytes = savedBytes
        self.removedSensitiveTagCount = removedSensitiveTagCount
    }
}

/// Attachment classification and filename/content-type helpers for image privacy scrubbing.
public enum ImagePrivacyHelper: Sendable {
    public static let supportedExtensions: Set<String> = [
        "jpg", "jpeg", "png", "heic", "heif", "tiff", "tif", "webp"
    ]

    /// Returns `true` when the attachment is a supported bitmap image suitable for ImageIO inspection/scrubbing.
    public static func isImageAttachment(_ attachment: ComposeAttachment) -> Bool {
        let ext = (attachment.filename.trimmingCharacters(in: .whitespacesAndNewlines) as NSString)
            .pathExtension
            .lowercased()
        let mime = attachment.contentType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if ext == "svg" || mime == "image/svg+xml" || ext == "gif" || mime == "image/gif" {
            return false
        }
        if supportedExtensions.contains(ext) {
            return true
        }
        return mime.hasPrefix("image/")
    }

    /// Resolves an accurate MIME type from a filename when `ComposeAttachment` falls back to `application/octet-stream`.
    public static func resolvedContentType(for filename: String, fallback: String) -> String {
        let ext = (filename.trimmingCharacters(in: .whitespacesAndNewlines) as NSString)
            .pathExtension
            .lowercased()
        switch ext {
        case "jpg", "jpeg":
            return "image/jpeg"
        case "png":
            return "image/png"
        case "heic":
            return "image/heic"
        case "heif":
            return "image/heif"
        case "tiff", "tif":
            return "image/tiff"
        case "webp":
            return "image/webp"
        default:
            let trimmed = fallback.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? ComposeAttachment.inferContentType(forFilename: filename) : trimmed
        }
    }

    /// Replaces the file extension when transcoding (e.g., HEIC/TIFF/WebP -> JPEG).
    public static func replacingExtension(of filename: String, with newExtension: String) -> String {
        let trimmed = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "image.\(newExtension)" }
        let ns = trimmed as NSString
        let currentExt = ns.pathExtension.lowercased()
        if (newExtension == "jpg" && (currentExt == "jpg" || currentExt == "jpeg"))
            || currentExt == newExtension.lowercased() {
            return trimmed
        }
        let stem = ns.deletingPathExtension
        let base = stem.isEmpty ? "image" : stem
        return "\(base).\(newExtension)"
    }
}
