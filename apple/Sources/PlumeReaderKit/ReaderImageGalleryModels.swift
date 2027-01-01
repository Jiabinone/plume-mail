import CoreGraphics
import Foundation
import PlumeModels

/// Represents a single raster image attachment extracted from a message detail for the gallery and lightbox.
public struct ReaderImageItem: Identifiable, Codable, Sendable, Hashable {
    public var id: String { "\(messageId):\(partId)" }
    public let messageId: String
    public let partId: String
    public let displayName: String
    public let safeExportName: String
    public let contentType: String
    public let sizeBytes: UInt64
    public let formatBadge: String
    public let fileExtension: String
    public let requiresSafetyConfirmation: Bool

    public init(
        messageId: String,
        partId: String,
        displayName: String,
        safeExportName: String,
        contentType: String,
        sizeBytes: UInt64,
        formatBadge: String,
        fileExtension: String,
        requiresSafetyConfirmation: Bool = false
    ) {
        self.messageId = messageId
        self.partId = partId
        self.displayName = displayName
        self.safeExportName = safeExportName
        self.contentType = contentType
        self.sizeBytes = sizeBytes
        self.formatBadge = formatBadge
        self.fileExtension = fileExtension
        self.requiresSafetyConfirmation = requiresSafetyConfirmation
    }
}

/// Supported zoom presets in the lightbox viewer.
public enum ReaderImageZoomPreset: String, CaseIterable, Codable, Sendable, Hashable {
    case fit
    case x100
    case x150
    case x200

    /// Explicit zoom scale multiplier, or `nil` when fitting the viewport automatically.
    public var scaleFactor: CGFloat? {
        switch self {
        case .fit: nil
        case .x100: 1.0
        case .x150: 1.5
        case .x200: 2.0
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReaderImageGalleryL10n.string("reader_gallery.zoom.\(rawValue)", localeCode: localeCode)
    }
}

/// Aggregate metadata summary for a message's image gallery.
public struct ReaderImageGallerySummary: Sendable, Hashable {
    public let items: [ReaderImageItem]
    public let totalSizeBytes: UInt64
    public let formatCounts: [String: Int]

    public var count: Int { items.count }

    public init(
        items: [ReaderImageItem],
        totalSizeBytes: UInt64,
        formatCounts: [String: Int]
    ) {
        self.items = items
        self.totalSizeBytes = totalSizeBytes
        self.formatCounts = formatCounts
    }
}

/// Collision-free export destination entry for batch-saving gallery images.
public struct ReaderImageExportPlanEntry: Identifiable, Sendable, Hashable {
    public var id: String { itemId }
    public let itemId: String
    public let sourcePartId: String
    public let targetFilename: String

    public init(itemId: String, sourcePartId: String, targetFilename: String) {
        self.itemId = itemId
        self.sourcePartId = sourcePartId
        self.targetFilename = targetFilename
    }
}
