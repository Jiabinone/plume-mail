import AppKit
import Foundation
import PlumeModels
import SwiftUI
import Testing
@testable import PlumeApp

@Suite("附件列表元数据")
struct AttachmentRowPresentationTests {
    @Test func compactSenderKeepsNameAndFullSenderKeepsContext() {
        let row = presentation(name: "  Lin Zhiyao (Calendar) ", address: "lin@example.com")
        #expect(row.compactSender == "Lin Zhiyao")
        #expect(row.fullSender == "Lin Zhiyao (Calendar) <lin@example.com>")
    }

    @Test func senderWithoutNameUsesAddress() {
        let row = presentation(name: "  ", address: " no-reply@example.com ")
        #expect(row.compactSender == "no-reply@example.com")
        #expect(row.fullSender == "no-reply@example.com")
    }

    @Test func meaningfulParenthesesInsideNameArePreserved() {
        let row = presentation(name: "Jordan (Jo) Lee", address: "jordan@example.com")
        #expect(row.compactSender == "Jordan (Jo) Lee")
    }

    @Test(arguments: ["en_US", "zh_Hans_CN"])
    func sameYearMayOmitYearButCrossYearKeepsIt(locale: String) {
        let sameYear = presentation(timestamp: 1_799_928_000, locale: locale) // 2027-01-14 12:00 UTC
        let crossYear = presentation(timestamp: 1_768_392_000, locale: locale) // 2026-01-14 12:00 UTC
        #expect(!sameYear.compactDate.contains("2027"))
        #expect(sameYear.fullDate.contains("2027"))
        #expect(crossYear.compactDate.contains("2026"))
        #expect(crossYear.compactDate == crossYear.fullDate)
    }

    @Test func sizeRemainsAvailableInTheMetadata() {
        let row = presentation()
        #expect(row.size == "512 bytes")
        #expect(row.fullMetadata.contains("512 bytes"))
    }

    @MainActor
    @Test func longSenderMovesDateAndSizeToAnotherLineInNarrowColumn() {
        let row = presentation(
            name: "Alexandria Catherine Montgomery-Wellington",
            address: "alexandria@example.com"
        )
        let metadata = AttachmentRowMetadataView(presentation: row, accountColor: .blue)
        // 与生产行一致，给图标、行内边距及列表缩进预留宽度。
        let narrow = NSHostingView(rootView: metadata.padding(.leading, 76).frame(width: 300))
        let wide = NSHostingView(rootView: metadata.padding(.leading, 76).frame(width: 620))
        narrow.layoutSubtreeIfNeeded()
        wide.layoutSubtreeIfNeeded()
        #expect(narrow.fittingSize.height > wide.fittingSize.height)
        #expect(row.fullMetadata.contains("Alexandria Catherine Montgomery-Wellington <alexandria@example.com>"))
    }

    private func presentation(
        name: String = "Lin Zhiyao",
        address: String = "lin@example.com",
        timestamp: Int64 = 1_799_928_000,
        locale: String = "en_US"
    ) -> AttachmentRowPresentation {
        let item = IndexedAttachmentItem(
            messageId: "message",
            accountId: "work",
            partId: "1",
            filename: "invite.ics",
            contentType: "text/calendar",
            sizeBytes: 512,
            category: .documents,
            senderName: name,
            senderAddr: address,
            subject: "Design review",
            messageDateTs: timestamp
        )
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return AttachmentRowPresentation(
            item: item,
            locale: Locale(identifier: locale),
            now: Date(timeIntervalSince1970: 1_800_273_600),
            calendar: calendar
        )
    }
}
