import CoreGraphics
import Foundation
import PlumeModels

/// Built-in and custom stamp presets for outbound confidential watermarks.
public enum WatermarkPreset: String, Codable, Sendable, CaseIterable, Identifiable {
    case confidential
    case draft
    case doNotForward
    case internalOnly
    case custom

    public var id: String { rawValue }

    public func localizedLabel(localeCode: String) -> String {
        let key: String
        switch self {
        case .confidential: key = "watermark.preset.confidential"
        case .draft: key = "watermark.preset.draft"
        case .doNotForward: key = "watermark.preset.do_not_forward"
        case .internalOnly: key = "watermark.preset.internal_only"
        case .custom: key = "watermark.preset.custom"
        }
        return ComposeWatermarkL10n.string(key, localeCode: localeCode)
    }

    public func defaultStampText(localeCode: String) -> String {
        let key: String
        switch self {
        case .confidential: key = "watermark.stamp.confidential"
        case .draft: key = "watermark.stamp.draft"
        case .doNotForward: key = "watermark.stamp.do_not_forward"
        case .internalOnly: key = "watermark.stamp.internal_only"
        case .custom: key = "watermark.stamp.confidential"
        }
        return ComposeWatermarkL10n.string(key, localeCode: localeCode)
    }
}

/// Spatial layout strategy for watermark rendering on PDF pages and images.
public enum WatermarkPlacement: String, Codable, Sendable, CaseIterable, Identifiable {
    case diagonalTiled
    case centerDiagonal
    case bottomBanner

    public var id: String { rawValue }

    public func localizedLabel(localeCode: String) -> String {
        let key: String
        switch self {
        case .diagonalTiled: key = "watermark.placement.diagonal_tiled"
        case .centerDiagonal: key = "watermark.placement.center_diagonal"
        case .bottomBanner: key = "watermark.placement.bottom_banner"
        }
        return ComposeWatermarkL10n.string(key, localeCode: localeCode)
    }
}

/// Calibrated Atelier ink colors for confidential watermark text and provenance banners.
public enum WatermarkTint: String, Codable, Sendable, CaseIterable, Identifiable {
    case slate
    case crimson
    case amber
    case blue

    public var id: String { rawValue }

    public var rgbComponents: (red: CGFloat, green: CGFloat, blue: CGFloat) {
        switch self {
        case .slate:
            return (0.28, 0.33, 0.42)
        case .crimson:
            return (0.76, 0.14, 0.18)
        case .amber:
            return (0.74, 0.42, 0.06)
        case .blue:
            return (0.16, 0.36, 0.78)
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        ComposeWatermarkL10n.string("watermark.tint.\(rawValue)", localeCode: localeCode)
    }
}

/// Configuration controlling watermark content, layout, ink color, opacity, angle, and scale.
public struct WatermarkOptions: Codable, Sendable, Equatable, Hashable {
    public static let minOpacity: Double = 0.08
    public static let maxOpacity: Double = 0.60
    public static let minAngleDegrees: Double = -60.0
    public static let maxAngleDegrees: Double = 60.0
    public static let minFontScale: Double = 0.6
    public static let maxFontScale: Double = 1.8

    public var preset: WatermarkPreset
    public var customText: String
    public var includeRecipient: Bool
    public var includeDate: Bool
    public var placement: WatermarkPlacement
    public var tint: WatermarkTint
    public var opacity: Double
    public var angleDegrees: Double
    public var fontScale: Double

    public init(
        preset: WatermarkPreset = .confidential,
        customText: String = "",
        includeRecipient: Bool = true,
        includeDate: Bool = true,
        placement: WatermarkPlacement = .diagonalTiled,
        tint: WatermarkTint = .crimson,
        opacity: Double = 0.22,
        angleDegrees: Double = -32,
        fontScale: Double = 1.0
    ) {
        self.preset = preset
        self.customText = customText
        self.includeRecipient = includeRecipient
        self.includeDate = includeDate
        self.placement = placement
        self.tint = tint
        self.opacity = Self.clampedOpacity(opacity)
        self.angleDegrees = Self.clampedAngle(angleDegrees)
        self.fontScale = Self.clampedFontScale(fontScale)
    }

    public static func clampedOpacity(_ value: Double) -> Double {
        guard value.isFinite else { return 0.22 }
        return min(maxOpacity, max(minOpacity, value))
    }

    public static func clampedAngle(_ value: Double) -> Double {
        guard value.isFinite else { return -32.0 }
        return min(maxAngleDegrees, max(minAngleDegrees, value))
    }

    public static func clampedFontScale(_ value: Double) -> Double {
        guard value.isFinite else { return 1.0 }
        return min(maxFontScale, max(minFontScale, value))
    }
}

/// Output of a local PDF or raster image watermark pass.
public struct WatermarkResult: Sendable, Equatable {
    public let data: Data
    public let filename: String
    public let contentType: String
    public let pageCount: Int
    public let byteSize: Int
    public let renderedText: String

    public init(
        data: Data,
        filename: String,
        contentType: String,
        pageCount: Int,
        byteSize: Int,
        renderedText: String
    ) {
        self.data = data
        self.filename = filename
        self.contentType = contentType
        self.pageCount = max(1, pageCount)
        self.byteSize = max(0, byteSize)
        self.renderedText = renderedText
    }
}

/// Attachment classification, macro text resolution, and idempotent filename helpers.
public enum ComposeWatermarkHelper: Sendable {
    public static let maxRecipientHintLength: Int = 34

    public static func isPDFAttachment(_ attachment: ComposeAttachment) -> Bool {
        let ext = (attachment.filename.trimmingCharacters(in: .whitespacesAndNewlines) as NSString)
            .pathExtension
            .lowercased()
        let mime = attachment.contentType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return ext == "pdf" || mime == "application/pdf"
    }

    public static func isImageAttachment(_ attachment: ComposeAttachment) -> Bool {
        ImagePrivacyHelper.isImageAttachment(attachment)
    }

    public static func isWatermarkSupported(_ attachment: ComposeAttachment) -> Bool {
        isPDFAttachment(attachment) || isImageAttachment(attachment)
    }

    /// Extracts the first recipient email address (or trimmed display token) from a raw `To:` field.
    public static func extractFirstRecipientHint(from rawTo: String) -> String? {
        let trimmed = rawTo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let firstEntry = trimmed
            .split(whereSeparator: { $0 == "," || $0 == ";" })
            .first?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !firstEntry.isEmpty else { return nil }

        if let openAngle = firstEntry.lastIndex(of: "<"),
           let closeAngle = firstEntry[openAngle...].firstIndex(of: ">") {
            let inside = String(firstEntry[firstEntry.index(after: openAngle)..<closeAngle])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !inside.isEmpty {
                return inside
            }
        }
        return firstEntry
    }

    /// Builds the final watermark stamp text from preset/custom text, recipient hint, and ISO date,
    /// cleanly truncating overly long recipient hints so stamps remain legible.
    public static func resolveText(
        options: WatermarkOptions,
        recipientHint: String?,
        date: Date = Date(),
        localeCode: String = "en"
    ) -> String {
        var parts: [String] = []

        let baseText: String
        if options.preset == .custom {
            let custom = options.customText.trimmingCharacters(in: .whitespacesAndNewlines)
            baseText = custom.isEmpty
                ? WatermarkPreset.confidential.defaultStampText(localeCode: localeCode)
                : custom
        } else {
            baseText = options.preset.defaultStampText(localeCode: localeCode)
        }
        parts.append(baseText)

        if options.includeRecipient,
           let rawHint = recipientHint?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawHint.isEmpty {
            let normalized = extractFirstRecipientHint(from: rawHint) ?? rawHint
            let clipped = truncateMiddleOrTail(normalized, maxLength: maxRecipientHintLength)
            if !clipped.isEmpty {
                parts.append(clipped)
            }
        }

        if options.includeDate {
            parts.append(isoDateString(for: date))
        }

        return parts.joined(separator: " · ")
    }

    /// Appends `_watermarked` before the file extension without duplicating an existing `_watermarked` suffix.
    public static func watermarkedFilename(from filename: String, contentType: String = "") -> String {
        let trimmed = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            let inferredExt = contentType.lowercased().contains("pdf") ? "pdf" : "png"
            return "document_watermarked.\(inferredExt)"
        }

        let ns = trimmed as NSString
        var ext = ns.pathExtension
        var stem = ns.deletingPathExtension

        if ext.isEmpty && !contentType.isEmpty {
            let mime = contentType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if mime == "application/pdf" {
                ext = "pdf"
            } else if mime == "image/png" {
                ext = "png"
            } else if mime == "image/jpeg" {
                ext = "jpg"
            }
        }

        if stem.isEmpty {
            stem = "document"
        }

        let suffix = "_watermarked"
        if stem.lowercased().hasSuffix(suffix) {
            return ext.isEmpty ? stem : "\(stem).\(ext)"
        }
        return ext.isEmpty ? "\(stem)\(suffix)" : "\(stem)\(suffix).\(ext)"
    }

    private static func isoDateString(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private static func truncateMiddleOrTail(_ text: String, maxLength: Int) -> String {
        guard text.count > maxLength, maxLength >= 8 else { return text }
        if let atIdx = text.firstIndex(of: "@") {
            let domain = String(text[atIdx...])
            let availableLocal = maxLength - domain.count - 1
            if availableLocal >= 3 {
                let prefix = String(text.prefix(availableLocal))
                return "\(prefix)…\(domain)"
            }
        }
        return "\(String(text.prefix(maxLength - 1)))…"
    }
}
