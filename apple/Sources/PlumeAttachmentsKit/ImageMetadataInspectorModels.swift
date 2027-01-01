import Foundation
import PlumeModels

/// Metadata domain category used for grouping and filtering extracted image tags.
public enum ImageMetadataCategory: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case locationGps = "location_gps"
    case cameraLens = "camera_lens"
    case captureSoftware = "capture_software"
    case iptcXmp = "iptc_xmp"
    case technicalColor = "technical_color"

    public var id: String { rawValue }
}

/// Filter chips for browsing extracted image metadata entries in the inspector UI.
public enum ImageMetadataFilter: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all
    case sensitive
    case locationGps = "location_gps"
    case cameraLens = "camera_lens"
    case captureSoftware = "capture_software"
    case iptcXmp = "iptc_xmp"
    case technicalColor = "technical_color"

    public var id: String { rawValue }

    public var category: ImageMetadataCategory? {
        switch self {
        case .all, .sensitive: return nil
        case .locationGps: return .locationGps
        case .cameraLens: return .cameraLens
        case .captureSoftware: return .captureSoftware
        case .iptcXmp: return .iptcXmp
        case .technicalColor: return .technicalColor
        }
    }
}

/// Privacy risk verdict for an inspected incoming image attachment.
public enum ImageMetadataRiskLevel: String, Codable, Sendable, CaseIterable, Comparable {
    case clean
    case caution
    case high

    private var rank: Int {
        switch self {
        case .clean: return 0
        case .caution: return 1
        case .high: return 2
        }
    }

    public static func < (lhs: ImageMetadataRiskLevel, rhs: ImageMetadataRiskLevel) -> Bool {
        lhs.rank < rhs.rank
    }
}

/// Scrub policy scope that determines whether a metadata entry will be removed.
public enum ImageMetadataScrubScope: String, Codable, Sendable, Hashable {
    case gps
    case cameraAndSerial = "camera_and_serial"
    case timestamps
    case iptcAndXmp = "iptc_and_xmp"
    case nonSensitive = "non_sensitive"
}

/// Single parsed metadata tag extracted from an image via ImageIO.
public struct ImageMetadataEntry: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let category: ImageMetadataCategory
    public let key: String
    public let rawKey: String
    public let value: String
    public let isSensitive: Bool
    public let scrubScope: ImageMetadataScrubScope

    public init(
        id: String? = nil,
        category: ImageMetadataCategory,
        key: String,
        rawKey: String,
        value: String,
        isSensitive: Bool,
        scrubScope: ImageMetadataScrubScope? = nil
    ) {
        self.id = id ?? "\(category.rawValue):\(rawKey)"
        self.category = category
        self.key = key
        self.rawKey = rawKey
        self.value = value
        self.isSensitive = isSensitive
        if let scrubScope {
            self.scrubScope = scrubScope
        } else {
            switch category {
            case .locationGps: self.scrubScope = .gps
            case .cameraLens: self.scrubScope = .cameraAndSerial
            case .captureSoftware: self.scrubScope = .timestamps
            case .iptcXmp: self.scrubScope = .iptcAndXmp
            case .technicalColor: self.scrubScope = .nonSensitive
            }
        }
    }

    /// Returns `true` when the active scrub policy will remove this tag.
    public func isRemovedBy(options: ImageMetadataScrubOptions) -> Bool {
        switch scrubScope {
        case .gps: return options.stripGps
        case .cameraAndSerial: return options.stripCameraAndSerial
        case .timestamps: return options.stripTimestamps
        case .iptcAndXmp: return options.stripIptcAndXmp
        case .nonSensitive: return false
        }
    }
}

/// Complete local ImageIO inspection summary for an incoming image attachment.
public struct ImageMetadataInspectionReport: Codable, Sendable, Equatable {
    public let filename: String
    public let formatIdentifier: String
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let byteSize: Int
    public let hasAlpha: Bool
    public let orientation: Int
    public let gpsDecimalSummary: String?
    public let riskLevel: ImageMetadataRiskLevel
    public let entries: [ImageMetadataEntry]
    public let sensitiveCount: Int
    public let xmpTagCount: Int
    public let isDemoSample: Bool

    public init(
        filename: String,
        formatIdentifier: String,
        pixelWidth: Int,
        pixelHeight: Int,
        byteSize: Int,
        hasAlpha: Bool,
        orientation: Int,
        gpsDecimalSummary: String?,
        riskLevel: ImageMetadataRiskLevel,
        entries: [ImageMetadataEntry],
        sensitiveCount: Int,
        xmpTagCount: Int,
        isDemoSample: Bool = false
    ) {
        self.filename = filename
        self.formatIdentifier = formatIdentifier
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.byteSize = byteSize
        self.hasAlpha = hasAlpha
        self.orientation = orientation
        self.gpsDecimalSummary = gpsDecimalSummary
        self.riskLevel = riskLevel
        self.entries = entries
        self.sensitiveCount = sensitiveCount
        self.xmpTagCount = xmpTagCount
        self.isDemoSample = isDemoSample
    }

    public var dimensionsSummary: String {
        "\(pixelWidth) × \(pixelHeight)"
    }

    public var formatDisplayName: String {
        let lower = formatIdentifier.lowercased()
        if lower.contains("jpeg") { return "JPEG" }
        if lower.contains("png") { return "PNG" }
        if lower.contains("heic") { return "HEIC" }
        if lower.contains("heif") { return "HEIF" }
        if lower.contains("tiff") { return "TIFF" }
        if lower.contains("webp") { return "WebP" }
        if lower.contains("gif") { return "GIF" }
        let ext = (filename as NSString).pathExtension.trimmingCharacters(in: .whitespacesAndNewlines)
        return ext.isEmpty ? "Image" : ext.uppercased()
    }

    public var isLossySource: Bool {
        let lower = formatIdentifier.lowercased()
        return lower.contains("jpeg") || lower.contains("heic") || lower.contains("heif") || lower.contains("webp")
    }
}

/// Granular user-configurable scrubbing options for exporting a clean copy of an incoming image.
public struct ImageMetadataScrubOptions: Codable, Sendable, Equatable {
    public var stripGps: Bool
    public var stripCameraAndSerial: Bool
    public var stripTimestamps: Bool
    public var stripIptcAndXmp: Bool
    public var preserveOrientation: Bool
    public var outputQuality: Double

    public init(
        stripGps: Bool = true,
        stripCameraAndSerial: Bool = true,
        stripTimestamps: Bool = true,
        stripIptcAndXmp: Bool = true,
        preserveOrientation: Bool = true,
        outputQuality: Double = 0.92
    ) {
        self.stripGps = stripGps
        self.stripCameraAndSerial = stripCameraAndSerial
        self.stripTimestamps = stripTimestamps
        self.stripIptcAndXmp = stripIptcAndXmp
        self.preserveOrientation = preserveOrientation
        self.outputQuality = outputQuality
    }

    public var hasAnyStripEnabled: Bool {
        stripGps || stripCameraAndSerial || stripTimestamps || stripIptcAndXmp
    }

    public static func clampedQuality(_ value: Double) -> Double {
        min(1.0, max(0.30, value))
    }
}

/// Verified result of scrubbing an incoming image attachment with before/after re-inspection.
public struct ImageMetadataScrubResult: Codable, Sendable, Equatable {
    public let data: Data
    public let suggestedFilename: String
    public let contentType: String
    public let before: ImageMetadataInspectionReport
    public let after: ImageMetadataInspectionReport
    public let removedTagCount: Int
    public let savedBytes: Int

    public init(
        data: Data,
        suggestedFilename: String,
        contentType: String,
        before: ImageMetadataInspectionReport,
        after: ImageMetadataInspectionReport,
        removedTagCount: Int,
        savedBytes: Int
    ) {
        self.data = data
        self.suggestedFilename = suggestedFilename
        self.contentType = contentType
        self.before = before
        self.after = after
        self.removedTagCount = removedTagCount
        self.savedBytes = savedBytes
    }
}
