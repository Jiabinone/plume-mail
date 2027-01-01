import Foundation
import PlumeModels

/// Pure, deterministic engine for identifying raster image attachments, navigating the lightbox,
/// computing zoom/rotation states, and planning collision-free batch exports.
public enum ReaderImageGalleryEngine: Sendable {
    public static let supportedExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "tiff", "tif", "bmp",
    ]

    public static let supportedMimeTypes: Set<String> = [
        "image/png",
        "image/jpeg",
        "image/jpg",
        "image/pjpeg",
        "image/gif",
        "image/webp",
        "image/heic",
        "image/heif",
        "image/tiff",
        "image/x-tiff",
        "image/bmp",
        "image/x-ms-bmp",
    ]

    /// Returns `true` only for safe-extension raster image attachments (explicitly excluding SVG and disguised executables).
    public static func isImageAttachment(filename: String, contentType: String) -> Bool {
        let normalizedMime = normalizeMimeType(contentType)
        if normalizedMime == "image/svg+xml" {
            return false
        }

        let report = AttachmentSafetyAnalyzer.assess(filename: filename, contentType: contentType)
        if report.reasons.contains(.doubleExtension) || report.reasons.contains(.executableOrScript) {
            return false
        }

        if let ext = report.effectiveExtension, !ext.isEmpty {
            if ext == "svg" {
                return false
            }
            guard supportedExtensions.contains(ext) else {
                return false
            }
            return normalizedMime.isEmpty
                || normalizedMime == "application/octet-stream"
                || normalizedMime.hasPrefix("image/")
        }

        return supportedMimeTypes.contains(normalizedMime)
    }

    /// Extracts raster image items from a `MessageDetail`, sanitizing display names and preserving safety flags.
    public static func extractImageItems(from detail: MessageDetail) -> [ReaderImageItem] {
        detail.attachments.compactMap { att in
            guard isImageAttachment(filename: att.filename, contentType: att.contentType) else {
                return nil
            }
            let safety = AttachmentSafetyAnalyzer.assess(
                filename: att.filename,
                contentType: att.contentType,
                sizeBytes: att.sizeBytes
            )
            let ext = resolvedExtension(
                effectiveExtension: safety.effectiveExtension,
                normalizedMime: safety.normalizedContentType
            )
            let baseSafeName = AttachmentCachePathSanitizer.safeFilename(
                safety.sanitizedDisplayName,
                fallbackPartId: att.partId
            )
            let currentExt = (baseSafeName as NSString).pathExtension
            let safeExportName = (currentExt.isEmpty && !ext.isEmpty)
                ? "\(baseSafeName).\(ext)"
                : baseSafeName
            let badge = formatFormatBadge(filename: safety.sanitizedDisplayName, contentType: att.contentType)

            return ReaderImageItem(
                messageId: detail.summary.id,
                partId: att.partId,
                displayName: safety.sanitizedDisplayName,
                safeExportName: safeExportName,
                contentType: att.contentType,
                sizeBytes: att.sizeBytes,
                formatBadge: badge,
                fileExtension: ext,
                requiresSafetyConfirmation: safety.requiresConfirmation
            )
        }
    }

    /// Aggregates total byte size and per-format counts across extracted gallery items.
    public static func summarize(_ items: [ReaderImageItem]) -> ReaderImageGallerySummary {
        var totalSize: UInt64 = 0
        var formatCounts: [String: Int] = [:]

        for item in items {
            let (next, overflow) = totalSize.addingReportingOverflow(item.sizeBytes)
            totalSize = overflow ? UInt64.max : next
            formatCounts[item.formatBadge, default: 0] += 1
        }

        return ReaderImageGallerySummary(
            items: items,
            totalSizeBytes: totalSize,
            formatCounts: formatCounts
        )
    }

    /// Wraps an index delta across `[0, count)` for cyclic `←`/`→` lightbox navigation.
    public static func wrappedIndex(current: Int, delta: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let remainder = (current + delta) % count
        return remainder >= 0 ? remainder : remainder + count
    }

    /// Steps between ordered zoom presets, clamping at `.fit` and `.x200` without wrapping.
    public static func nextZoomPreset(from current: ReaderImageZoomPreset, delta: Int) -> ReaderImageZoomPreset {
        let presets = ReaderImageZoomPreset.allCases
        guard let index = presets.firstIndex(of: current) else { return .fit }
        let target = min(max(0, index + delta), presets.count - 1)
        return presets[target]
    }

    /// Advances rotation by 90° clockwise or counter-clockwise, normalized to `0 / 90 / 180 / 270`.
    public static func nextRotationDegrees(from current: Int, clockwise: Bool = true) -> Int {
        let step = clockwise ? 90 : -90
        let normalized = ((current % 360) + 360) % 360
        let next = ((normalized + step) % 360 + 360) % 360
        return ((next / 90) * 90) % 360
    }

    /// Formats pixel dimensions (e.g. `"1920 × 1080"`), returning `"—"` when invalid.
    public static func formatDimensions(width: Int, height: Int) -> String {
        guard width > 0, height > 0 else { return "—" }
        return "\(width) × \(height)"
    }

    /// Returns a normalized uppercase format badge (e.g. `"PNG"`, `"JPEG"`, `"TIFF"`).
    public static func formatFormatBadge(filename: String, contentType: String) -> String {
        let report = AttachmentSafetyAnalyzer.assess(filename: filename, contentType: contentType)
        let ext = resolvedExtension(
            effectiveExtension: report.effectiveExtension,
            normalizedMime: report.normalizedContentType
        )
        switch ext {
        case "png": return "PNG"
        case "jpg": return "JPG"
        case "jpeg": return "JPEG"
        case "gif": return "GIF"
        case "webp": return "WEBP"
        case "heic": return "HEIC"
        case "heif": return "HEIF"
        case "tif", "tiff": return "TIFF"
        case "bmp": return "BMP"
        default: return "IMG"
        }
    }

    /// Plans collision-free export filenames for all gallery items, sanitizing traversal/control chars
    /// and appending `" (2)"`, `" (3)"`, etc. against both prior items and pre-existing directory entries.
    public static func buildExportPlan(
        for items: [ReaderImageItem],
        existingFilenames: Set<String> = []
    ) -> [ReaderImageExportPlanEntry] {
        var usedLowercase = Set(existingFilenames.map { $0.lowercased() })
        var entries: [ReaderImageExportPlanEntry] = []
        entries.reserveCapacity(items.count)

        for item in items {
            let safeBase = AttachmentCachePathSanitizer.safeFilename(
                item.safeExportName,
                fallbackPartId: item.partId
            )
            let currentExt = (safeBase as NSString).pathExtension
            let initialName = (currentExt.isEmpty && !item.fileExtension.isEmpty)
                ? "\(safeBase).\(item.fileExtension)"
                : safeBase

            var chosenName = initialName
            if usedLowercase.contains(chosenName.lowercased()) {
                let nsName = initialName as NSString
                let stem = nsName.deletingPathExtension
                let ext = nsName.pathExtension
                var suffix = 2
                while true {
                    let candidate = ext.isEmpty
                        ? "\(stem) (\(suffix))"
                        : "\(stem) (\(suffix)).\(ext)"
                    if !usedLowercase.contains(candidate.lowercased()) {
                        chosenName = candidate
                        break
                    }
                    suffix += 1
                }
            }

            usedLowercase.insert(chosenName.lowercased())
            entries.append(
                ReaderImageExportPlanEntry(
                    itemId: item.id,
                    sourcePartId: item.partId,
                    targetFilename: chosenName
                )
            )
        }

        return entries
    }

    private static func normalizeMimeType(_ raw: String) -> String {
        let base = raw.split(separator: ";", maxSplits: 1).first.map(String.init) ?? raw
        return base.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func resolvedExtension(effectiveExtension: String?, normalizedMime: String) -> String {
        if let ext = effectiveExtension?.lowercased(), supportedExtensions.contains(ext) {
            return ext
        }
        switch normalizedMime {
        case "image/png": return "png"
        case "image/jpeg", "image/jpg", "image/pjpeg": return "jpg"
        case "image/gif": return "gif"
        case "image/webp": return "webp"
        case "image/heic": return "heic"
        case "image/heif": return "heif"
        case "image/tiff", "image/x-tiff": return "tiff"
        case "image/bmp", "image/x-ms-bmp": return "bmp"
        default: return ""
        }
    }
}
