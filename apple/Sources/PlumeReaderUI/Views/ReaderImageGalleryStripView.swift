import AppKit
import ImageIO
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI

/// Loaded raster image payload with decoded `NSImage`, pixel dimensions, and raw bytes for export/clipboard.
struct ReaderLoadedImagePayload {
    let image: NSImage
    let rawData: Data
    let pixelWidth: Int
    let pixelHeight: Int
    let isDemoPreview: Bool
}

/// Shared loader, cache bridge, demo card renderer, and batch exporter used by both the gallery strip and lightbox.
@MainActor
enum ReaderImageGalleryLoader {
    static func loadImage(
        for item: ReaderImageItem,
        accountId: String,
        store: AppStore,
        allowDemoFallback: Bool
    ) async throws -> ReaderLoadedImagePayload {
        let isDemo = store.isDemoMode || store.launchDemoMode
        var resolvedData: Data?

        if let cached = store.cachedAttachmentURLs.value(forKey: item.id),
           FileManager.default.fileExists(atPath: cached.url.path),
           let diskData = try? Data(contentsOf: cached.url) {
            resolvedData = diskData
        } else {
            do {
                let res = try await store.client.downloadAttachment(messageId: item.messageId, partId: item.partId)
                if let decoded = Data(base64Encoded: res.dataBase64, options: .ignoreUnknownCharacters) {
                    resolvedData = decoded
                    cacheAttachmentBytes(decoded, item: item, accountId: accountId, store: store)
                }
            } catch {
                if !(isDemo && allowDemoFallback) {
                    throw error
                }
            }
        }

        if let data = resolvedData, let decoded = decodeImage(from: data) {
            if isDemo && allowDemoFallback && decoded.width <= 64 && decoded.height <= 64 {
                return makeDemoPreviewPayload(for: item)
            }
            return ReaderLoadedImagePayload(
                image: decoded.image,
                rawData: data,
                pixelWidth: decoded.width,
                pixelHeight: decoded.height,
                isDemoPreview: false
            )
        }

        if isDemo && allowDemoFallback {
            return makeDemoPreviewPayload(for: item)
        }

        throw NSError(
            domain: "PlumeReaderImageGallery",
            code: 1,
            userInfo: [
                NSLocalizedDescriptionKey: ReaderImageGalleryL10n.string(
                    "reader_gallery.error.decode_failed",
                    localeCode: store.effectiveLocaleCode
                ),
            ]
        )
    }

    static func saveAllImages(
        items: [ReaderImageItem],
        accountId: String,
        store: AppStore,
        onFeedback: ((String, Bool) -> Void)? = nil
    ) async {
        let localeCode = store.effectiveLocaleCode
        let panel = NSOpenPanel()
        panel.title = ReaderImageGalleryL10n.string("reader_gallery.panel.save_all_title", localeCode: localeCode)
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let folderURL = panel.url else { return }

        let existing = (try? FileManager.default.contentsOfDirectory(atPath: folderURL.path)) ?? []
        let plan = ReaderImageGalleryEngine.buildExportPlan(for: items, existingFilenames: Set(existing))
        let itemMap = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })

        var savedCount = 0
        var failedCount = 0

        for entry in plan {
            guard let item = itemMap[entry.itemId] else {
                failedCount += 1
                continue
            }
            do {
                let payload = try await loadImage(
                    for: item,
                    accountId: accountId,
                    store: store,
                    allowDemoFallback: true
                )
                let destURL = folderURL.appendingPathComponent(entry.targetFilename)
                try payload.rawData.write(to: destURL, options: .atomic)
                savedCount += 1
            } catch {
                failedCount += 1
            }
        }

        if failedCount == 0 {
            let msg = ReaderImageGalleryL10n.format(
                "reader_gallery.feedback.saved_all",
                localeCode: localeCode,
                savedCount,
                folderURL.lastPathComponent
            )
            store.showActionToast(msg)
            onFeedback?(msg, false)
        } else {
            let msg = ReaderImageGalleryL10n.format(
                "reader_gallery.error.save_all_partial",
                localeCode: localeCode,
                savedCount,
                items.count,
                failedCount
            )
            store.showError(msg)
            onFeedback?(msg, true)
        }
    }

    private static func cacheAttachmentBytes(
        _ data: Data,
        item: ReaderImageItem,
        accountId: String,
        store: AppStore
    ) {
        let dirSegment = AttachmentCachePathSanitizer.safeDirectorySegment(
            messageId: item.messageId,
            partId: item.partId
        )
        let dirURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("plume-attachments", isDirectory: true)
            .appendingPathComponent(dirSegment, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
            let fileURL = dirURL.appendingPathComponent(item.safeExportName)
            try data.write(to: fileURL, options: .atomic)
            store.cachedAttachmentURLs[item.id] = (accountId: accountId, url: fileURL)
        } catch {
            // Non-fatal cache miss; image remains usable in memory.
        }
    }

    private static func decodeImage(from data: Data) -> (image: NSImage, width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            guard let fallback = NSImage(data: data) else { return nil }
            let size = fallback.size
            return (fallback, max(1, Int(size.width)), max(1, Int(size.height)))
        }
        let width = cgImage.width
        let height = cgImage.height
        let image = NSImage(cgImage: cgImage, size: NSSize(width: width, height: height))
        return (image, width, height)
    }

    private static func makeDemoPreviewPayload(for item: ReaderImageItem) -> ReaderLoadedImagePayload {
        let width = 1200
        let height = 780
        let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: width,
            pixelsHigh: height,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        )!
        NSGraphicsContext.saveGraphicsState()
        if let ctx = NSGraphicsContext(bitmapImageRep: rep) {
            NSGraphicsContext.current = ctx
            let bounds = NSRect(x: 0, y: 0, width: width, height: height)
            let bgGradient = NSGradient(colors: [
                NSColor(calibratedRed: 0.09, green: 0.12, blue: 0.22, alpha: 1.0),
                NSColor(calibratedRed: 0.16, green: 0.23, blue: 0.44, alpha: 1.0),
                NSColor(calibratedRed: 0.24, green: 0.36, blue: 0.68, alpha: 1.0),
            ])
            bgGradient?.draw(in: bounds, angle: 135)

            // Subtle geometric showcase frame representing a macOS app icon & design review card
            let cardRect = NSRect(x: 110, y: 110, width: width - 220, height: height - 220)
            let cardPath = NSBezierPath(roundedRect: cardRect, xRadius: 34, yRadius: 34)
            NSColor(white: 1.0, alpha: 0.10).setFill()
            cardPath.fill()
            NSColor(white: 1.0, alpha: 0.26).setStroke()
            cardPath.lineWidth = 2
            cardPath.stroke()

            let iconRect = NSRect(x: width / 2 - 120, y: height / 2 - 40, width: 240, height: 240)
            let iconPath = NSBezierPath(roundedRect: iconRect, xRadius: 56, yRadius: 56)
            let iconGrad = NSGradient(colors: [
                NSColor(calibratedRed: 0.38, green: 0.52, blue: 0.98, alpha: 1.0),
                NSColor(calibratedRed: 0.25, green: 0.36, blue: 0.85, alpha: 1.0),
            ])
            iconGrad?.draw(in: iconPath, angle: 120)
            NSColor(white: 1.0, alpha: 0.45).setStroke()
            iconPath.lineWidth = 3
            iconPath.stroke()

            let emblemAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 112, weight: .semibold),
                .foregroundColor: NSColor.white,
            ]
            let emblem = NSAttributedString(string: "✦", attributes: emblemAttrs)
            let emblemSize = emblem.size()
            emblem.draw(at: NSPoint(
                x: iconRect.midX - emblemSize.width / 2,
                y: iconRect.midY - emblemSize.height / 2 + 4
            ))

            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 34, weight: .semibold),
                .foregroundColor: NSColor.white,
            ]
            let titleStr = NSAttributedString(string: item.displayName, attributes: titleAttrs)
            let titleSize = titleStr.size()
            titleStr.draw(at: NSPoint(x: (CGFloat(width) - titleSize.width) / 2, y: 235))

            let metaText = "\(item.formatBadge) · \(width) × \(height)"
            let metaAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedSystemFont(ofSize: 22, weight: .medium),
                .foregroundColor: NSColor(white: 1.0, alpha: 0.78),
            ]
            let metaStr = NSAttributedString(string: metaText, attributes: metaAttrs)
            let metaSize = metaStr.size()
            metaStr.draw(at: NSPoint(x: (CGFloat(width) - metaSize.width) / 2, y: 185))
        }
        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: NSSize(width: width, height: height))
        image.addRepresentation(rep)
        let pngData = rep.representation(using: .png, properties: [:]) ?? Data()
        return ReaderLoadedImagePayload(
            image: image,
            rawData: pngData,
            pixelWidth: width,
            pixelHeight: height,
            isDemoPreview: true
        )
    }
}

/// Compact Atelier thumbnail strip shown above attachment chips when an email contains raster images.
package struct ReaderImageGalleryStripView: View {
    package let detail: MessageDetail
    package let items: [ReaderImageItem]
    @Bindable package var store: AppStore
    package let onOpenLightbox: (Int) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var thumbnails: [String: NSImage] = [:]
    @State private var loadingIds: Set<String> = []
    @State private var isSavingAll = false
    @State private var pendingRiskRequest: AttachmentRiskConfirmationRequest?

    private var localeCode: String { store.effectiveLocaleCode }
    private var summary: ReaderImageGallerySummary { ReaderImageGalleryEngine.summarize(items) }


    package init(
        detail: MessageDetail,
        items: [ReaderImageItem],
        store: AppStore,
        onOpenLightbox: @escaping (Int) -> Void
    ) {
        self.detail = detail
        self.items = items
        self.store = store
        self.onOpenLightbox = onOpenLightbox
    }
    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            headerRow
            thumbnailScrollStrip
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                palette.isDark ? palette.specularRimGradient : LinearGradient(
                    colors: [palette.borderSubtle, palette.borderSubtle],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1
            )
        )
        .padding(.horizontal, PlumeMetrics.space6)
        .attachmentRiskConfirmationAlert(request: $pendingRiskRequest, localeCode: localeCode)
        .task(id: "\(detail.summary.id):\(items.map(\.id).joined(separator: ","))") {
            await preloadSafeThumbnails()
        }
    }

    private var headerRow: some View {
        let countText = summary.count == 1
            ? l("reader_gallery.strip.count_single")
            : lf("reader_gallery.strip.count", summary.count)
        let sizeText = AttachmentSizeFormatter.format(bytes: summary.totalSizeBytes, locale: store.effectiveLocale)

        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            Text(l("reader_gallery.strip.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)

            Text("\(countText) · \(sizeText)")
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.surfaceSubtle))

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(
                title: l("reader_gallery.strip.open_gallery"),
                systemImage: "arrow.up.left.and.arrow.down.right"
            ) {
                handleOpenIndex(0)
            }

            PlumeSubtlePillButton(
                title: l("reader_gallery.strip.save_all"),
                systemImage: "square.and.arrow.down.on.square",
                isLoading: isSavingAll
            ) {
                handleSaveAll()
            }
        }
    }

    private var thumbnailScrollStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: PlumeMetrics.space2) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    ReaderGalleryThumbnailCard(
                        item: item,
                        thumbnail: thumbnails[item.id],
                        isLoading: loadingIds.contains(item.id),
                        localeCode: localeCode
                    ) {
                        handleOpenIndex(index)
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func handleOpenIndex(_ index: Int) {
        guard items.indices.contains(index) else { return }
        let item = items[index]
        if item.requiresSafetyConfirmation {
            let report = AttachmentSafetyAnalyzer.assess(
                filename: item.displayName,
                contentType: item.contentType,
                sizeBytes: item.sizeBytes
            )
            pendingRiskRequest = AttachmentRiskConfirmationRequest(report: report) {
                onOpenLightbox(index)
            }
        } else {
            onOpenLightbox(index)
        }
    }

    private func handleSaveAll() {
        let risky = items.first(where: \.requiresSafetyConfirmation)
        if let risky {
            let report = AttachmentSafetyAnalyzer.assess(
                filename: risky.displayName,
                contentType: risky.contentType,
                sizeBytes: risky.sizeBytes
            )
            pendingRiskRequest = AttachmentRiskConfirmationRequest(report: report) {
                Task { await runSaveAll() }
            }
        } else {
            Task { await runSaveAll() }
        }
    }

    private func runSaveAll() async {
        guard !isSavingAll else { return }
        isSavingAll = true
        defer { isSavingAll = false }
        await ReaderImageGalleryLoader.saveAllImages(
            items: items,
            accountId: detail.summary.accountId,
            store: store
        )
    }

    private func preloadSafeThumbnails() async {
        for item in items where !item.requiresSafetyConfirmation && thumbnails[item.id] == nil {
            loadingIds.insert(item.id)
            defer { loadingIds.remove(item.id) }
            if let payload = try? await ReaderImageGalleryLoader.loadImage(
                for: item,
                accountId: detail.summary.accountId,
                store: store,
                allowDemoFallback: true
            ) {
                PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                    thumbnails[item.id] = payload.image
                }
            }
        }
    }

    private func l(_ key: String) -> String {
        ReaderImageGalleryL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: ReaderImageGalleryL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }
}

private struct ReaderGalleryThumbnailCard: View {
    let item: ReaderImageItem
    let thumbnail: NSImage?
    let isLoading: Bool
    let localeCode: String
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering = false

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                Group {
                    if item.requiresSafetyConfirmation {
                        safetyPlaceholder
                    } else if let thumbnail {
                        Image(nsImage: thumbnail)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                    } else if isLoading {
                        loadingPlaceholder
                    } else {
                        genericPlaceholder
                    }
                }
                .frame(width: 96, height: 68)
                .clipped()

                LinearGradient(
                    colors: [.clear, Color.black.opacity(0.68)],
                    startPoint: .center,
                    endPoint: .bottom
                )

                Text(item.displayName)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
            }
            .overlay(alignment: .topTrailing) {
                Text(item.requiresSafetyConfirmation ? ReaderImageGalleryL10n.string("reader_gallery.strip.risk_badge", localeCode: localeCode) : item.formatBadge)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(
                        Capsule().fill(
                            item.requiresSafetyConfirmation
                                ? palette.accentDanger.opacity(0.92)
                                : Color.black.opacity(0.55)
                        )
                    )
                    .padding(4)
            }
            .frame(width: 96, height: 68)
            .clipShape(shape)
            .overlay(
                shape.strokeBorder(
                    isHovering ? palette.accentPrimary : palette.borderSubtle,
                    lineWidth: isHovering ? 1.5 : 1
                )
            )
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(PlumePressButtonStyle())
        .onHover { isHovering = $0 }
        .help(item.displayName)
    }

    private var loadingPlaceholder: some View {
        ZStack {
            palette.surfaceSubtle
            ProgressView().controlSize(.small).scaleEffect(0.7)
        }
    }

    private var safetyPlaceholder: some View {
        ZStack {
            palette.accentDangerSoft
            Image(systemName: "exclamationmark.shield.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
        }
    }

    private var genericPlaceholder: some View {
        ZStack {
            palette.surfaceSubtle
            Image(systemName: "photo")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
        }
    }
}
