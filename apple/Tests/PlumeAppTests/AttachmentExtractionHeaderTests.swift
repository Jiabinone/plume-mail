import AppKit
import PlumeAttachmentsKit
import PlumeAttachmentsUI
import SwiftUI
import Testing

@Suite("附件正文标题布局")
@MainActor
struct AttachmentExtractionHeaderTests {
    @Test(arguments: ["en", "zh-Hans"])
    func extractedTextKeepsRoomForMetadataAndBothActions(locale: String) {
        let header = AttachmentExtractionHeader(
            localeCode: locale,
            badge: (label("attachment_index.badge.indexed", locale), .green, .clear),
            record: scannedRecord,
            canIndex: true,
            isIndexing: false,
            onCopy: {},
            onIndex: {}
        )

        let wide = size(of: header, width: 700)
        let narrow = size(of: header, width: 276)
        #expect(wide.height > 0 && wide.height < 32)
        #expect(narrow.height >= wide.height + 15)
    }

    @Test func minimumReaderWidthAccommodatesLongEnglishMetadata() {
        let header = AttachmentExtractionHeader(
            localeCode: "en",
            badge: ("Indexed", .green, .clear),
            record: scannedRecord,
            canIndex: true,
            isIndexing: true,
            onCopy: {},
            onIndex: {}
        )

        // 434 点正文栏扣除两侧外边距和卡片内边距后，标题可用 362 点。
        #expect(size(of: header, width: 362).height >= size(of: header, width: 700).height + 15)
    }

    @Test(arguments: ["en", "zh-Hans"])
    func statusWithoutActionsDoesNotAddAnEmptyRow(locale: String) {
        let header = AttachmentExtractionHeader(
            localeCode: locale,
            badge: (label("attachment_index.badge.unsafe_skipped", locale), .red, .clear),
            record: nil,
            canIndex: false,
            isIndexing: false,
            onCopy: {},
            onIndex: {}
        )

        let narrow = size(of: header, width: 276)
        #expect(narrow.height > 0)
        #expect(narrow.height == size(of: header, width: 700).height)
    }

    private var scannedRecord: AttachmentContentRecord {
        AttachmentContentRecord(
            id: "scanned",
            filename: "scanned.pdf",
            contentType: "application/pdf",
            extractedText: "Sample",
            characterCount: 1_234_567,
            status: .indexed,
            extractionMethod: .visionOCR,
            ocrPageCount: 147
        )
    }

    private func label(_ key: String, _ locale: String) -> String {
        AttachmentContentIndexL10n.string(key, localeCode: locale)
    }

    private func size(of header: AttachmentExtractionHeader, width: CGFloat) -> CGSize {
        let hosted = NSHostingView(rootView: header.frame(width: width, alignment: .leading))
        hosted.layoutSubtreeIfNeeded()
        return hosted.fittingSize
    }
}
