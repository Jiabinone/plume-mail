import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

private func makeGalleryTestDetail(
    messageId: String = "work:INBOX:42",
    attachments: [AttachmentMeta]
) -> MessageDetail {
    let summary = MessageSummary(
        id: messageId,
        accountId: "work",
        folderPath: "INBOX",
        uid: 42,
        threadId: "thread-gallery",
        subject: "Design Review Assets",
        from: EmailAddress(name: "Lin Zhiyao", address: "zhiyao@studio.example.com"),
        to: [EmailAddress(name: "Jiabin", address: "jiabin@studio.example.com")],
        dateTs: 1_767_100_000,
        snippet: "Attached screenshots and receipt scan.",
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: !attachments.isEmpty,
        needsReply: false,
        otpCode: nil,
        category: .primary
    )
    return MessageDetail(
        summary: summary,
        cc: [],
        textBody: "Attached screenshots and receipt scan.",
        attachments: attachments
    )
}

@Test func imageAttachmentDetectionAcceptsRasterAndRejectsSvgOrNonImages() {
    let accepted: [(String, String)] = [
        ("Plume-Icon-Preview.png", "image/png"),
        ("IMG_4021.JPG", "image/jpeg"),
        ("mockup-v2.jpeg", "Image/JPEG; name=\"mockup-v2.jpeg\""),
        ("anim.gif", "image/gif"),
        ("hero.webp", "image/webp"),
        ("receipt.heic", "image/heic"),
        ("scan.heif", "image/heif"),
        ("diagram.tiff", "image/tiff"),
        ("scan-page.tif", "image/tiff"),
        ("bitmap.bmp", "image/bmp"),
        ("untitled", "image/png"),
        ("photo.png", "application/octet-stream"),
    ]

    for (filename, mime) in accepted {
        #expect(
            ReaderImageGalleryEngine.isImageAttachment(filename: filename, contentType: mime),
            "Expected raster image accepted for \(filename) (\(mime))"
        )
    }

    let rejected: [(String, String)] = [
        ("vector-logo.svg", "image/svg+xml"),
        ("vector-no-ext", "image/svg+xml; charset=utf-8"),
        ("Stripe-Receipt-2026-12.pdf", "application/pdf"),
        ("Q4-Release-Assets.zip", "application/zip"),
        ("Plume-HIG-Checklist.txt", "text/plain"),
        ("evil.png.exe", "image/png"),
        ("spoof.exe", "image/jpeg"),
        ("", ""),
        ("   ", "application/octet-stream"),
    ]

    for (filename, mime) in rejected {
        #expect(
            !ReaderImageGalleryEngine.isImageAttachment(filename: filename, contentType: mime),
            "Expected non-raster/unsafe file rejected for \(filename) (\(mime))"
        )
    }
}

@Test func extractImageItemsAndSummarizeFilterNonImagesAndPreserveSafety() {
    let detail = makeGalleryTestDetail(attachments: [
        AttachmentMeta(
            partId: "1",
            filename: "Plume-Icon-Preview.png",
            contentType: "image/png",
            sizeBytes: 4_096,
            contentId: nil,
            isInline: false
        ),
        AttachmentMeta(
            partId: "2",
            filename: "Receipt.pdf",
            contentType: "application/pdf",
            sizeBytes: 120_000,
            contentId: nil,
            isInline: false
        ),
        AttachmentMeta(
            partId: "3",
            filename: "logo.svg",
            contentType: "image/svg+xml",
            sizeBytes: 2_048,
            contentId: nil,
            isInline: false
        ),
        AttachmentMeta(
            partId: "4",
            filename: "\u{202E}receipt.jpg",
            contentType: "image/jpeg",
            sizeBytes: 8_192,
            contentId: nil,
            isInline: false
        ),
        AttachmentMeta(
            partId: "5",
            filename: "scan.TIF",
            contentType: "image/tiff",
            sizeBytes: 16_384,
            contentId: nil,
            isInline: true
        ),
    ])

    let items = ReaderImageGalleryEngine.extractImageItems(from: detail)
    #expect(items.count == 3)
    #expect(items.map(\.partId) == ["1", "4", "5"])
    #expect(items[0].id == "work:INBOX:42:1")
    #expect(items[0].formatBadge == "PNG")
    #expect(!items[0].requiresSafetyConfirmation)

    // Bidi-spoofed image keeps safety confirmation gate active and strips bidi control chars
    #expect(items[1].displayName == "receipt.jpg")
    #expect(items[1].requiresSafetyConfirmation)
    #expect(items[1].formatBadge == "JPG")

    #expect(items[2].formatBadge == "TIFF")

    let summary = ReaderImageGalleryEngine.summarize(items)
    #expect(summary.count == 3)
    #expect(summary.totalSizeBytes == 4_096 + 8_192 + 16_384)
    #expect(summary.formatCounts == ["PNG": 1, "JPG": 1, "TIFF": 1])
}

@Test func navigationZoomAndRotationStateMachinesHandleBoundaries() {
    // Cyclic index wrapping
    #expect(ReaderImageGalleryEngine.wrappedIndex(current: 0, delta: -1, count: 4) == 3)
    #expect(ReaderImageGalleryEngine.wrappedIndex(current: 3, delta: 1, count: 4) == 0)
    #expect(ReaderImageGalleryEngine.wrappedIndex(current: 1, delta: 5, count: 4) == 2)
    #expect(ReaderImageGalleryEngine.wrappedIndex(current: 0, delta: 1, count: 0) == 0)
    #expect(ReaderImageGalleryEngine.wrappedIndex(current: -2, delta: -3, count: 4) == 3)

    // Zoom preset stepping (clamped at .fit and .x200)
    #expect(ReaderImageGalleryEngine.nextZoomPreset(from: .fit, delta: -1) == .fit)
    #expect(ReaderImageGalleryEngine.nextZoomPreset(from: .fit, delta: 1) == .x100)
    #expect(ReaderImageGalleryEngine.nextZoomPreset(from: .x100, delta: 1) == .x150)
    #expect(ReaderImageGalleryEngine.nextZoomPreset(from: .x150, delta: 1) == .x200)
    #expect(ReaderImageGalleryEngine.nextZoomPreset(from: .x200, delta: 1) == .x200)
    #expect(ReaderImageGalleryEngine.nextZoomPreset(from: .x200, delta: -2) == .x100)

    // Rotation normalization (0 / 90 / 180 / 270)
    #expect(ReaderImageGalleryEngine.nextRotationDegrees(from: 0, clockwise: true) == 90)
    #expect(ReaderImageGalleryEngine.nextRotationDegrees(from: 90, clockwise: true) == 180)
    #expect(ReaderImageGalleryEngine.nextRotationDegrees(from: 180, clockwise: true) == 270)
    #expect(ReaderImageGalleryEngine.nextRotationDegrees(from: 270, clockwise: true) == 0)
    #expect(ReaderImageGalleryEngine.nextRotationDegrees(from: 0, clockwise: false) == 270)

    // Dimensions and format badges
    #expect(ReaderImageGalleryEngine.formatDimensions(width: 1920, height: 1080) == "1920 × 1080")
    #expect(ReaderImageGalleryEngine.formatDimensions(width: 0, height: 100) == "—")
    #expect(ReaderImageGalleryEngine.formatFormatBadge(filename: "raw.jpeg", contentType: "") == "JPEG")
    #expect(ReaderImageGalleryEngine.formatFormatBadge(filename: "untitled", contentType: "image/webp") == "WEBP")
}

@Test func buildExportPlanSanitizesTraversalAndAvoidsFilenameCollisions() {
    let detail = makeGalleryTestDetail(attachments: [
        AttachmentMeta(partId: "1", filename: "../../evil/photo.png", contentType: "image/png", sizeBytes: 100, contentId: nil, isInline: false),
        AttachmentMeta(partId: "2", filename: "photo.png", contentType: "image/png", sizeBytes: 200, contentId: nil, isInline: false),
        AttachmentMeta(partId: "3", filename: "PHOTO.PNG", contentType: "image/png", sizeBytes: 300, contentId: nil, isInline: false),
        AttachmentMeta(partId: "4", filename: "clipboard", contentType: "image/jpeg", sizeBytes: 400, contentId: nil, isInline: false),
    ])

    let items = ReaderImageGalleryEngine.extractImageItems(from: detail)
    let plan = ReaderImageGalleryEngine.buildExportPlan(
        for: items,
        existingFilenames: ["clipboard.jpg"]
    )

    #expect(plan.count == 4)
    #expect(plan[0].targetFilename == "photo.png")
    #expect(plan[1].targetFilename == "photo (2).png")
    #expect(plan[2].targetFilename == "PHOTO (3).PNG")
    #expect(plan[3].targetFilename == "clipboard (2).jpg")
    #expect(plan.allSatisfy { !$0.targetFilename.contains("/") && !$0.targetFilename.contains("..") })
}

@Test func readerImageGalleryL10nEnAndZhParity() {
    let enKeys = Set(ReaderImageGalleryL10n.enTable.keys)
    let zhKeys = Set(ReaderImageGalleryL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = ReaderImageGalleryL10n.enTable[key]!
        let zhVal = ReaderImageGalleryL10n.zhHansTable[key]!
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

    for preset in ReaderImageZoomPreset.allCases {
        #expect(!preset.localizedTitle(localeCode: "en").isEmpty)
        #expect(!preset.localizedTitle(localeCode: "zh-Hans").isEmpty)
    }
}
