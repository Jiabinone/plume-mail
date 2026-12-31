import Foundation
import Testing
@testable import PlumeModels

@Test func attachmentSizeFormatterFormatsZeroAndBytes() {
    let en = Locale(identifier: "en")
    let zh = Locale(identifier: "zh-Hans")

    let enZero = AttachmentSizeFormatter.format(bytes: 0, locale: en)
    let zhZero = AttachmentSizeFormatter.format(bytes: 0, locale: zh)
    #expect(!enZero.isEmpty)
    #expect(!zhZero.isEmpty)
    #expect(enZero.contains("0") || enZero.localizedCaseInsensitiveContains("zero"))
    #expect(zhZero.contains("0") || zhZero.contains("零"))

    let enBytes = AttachmentSizeFormatter.format(bytes: 512, locale: en)
    let zhBytes = AttachmentSizeFormatter.format(bytes: 512, locale: zh)
    #expect(enBytes.contains("512"))
    #expect(zhBytes.contains("512"))
    #expect(enBytes.localizedCaseInsensitiveContains("byte"))
    #expect(zhBytes.contains("字节"))
}

@Test func attachmentSizeFormatterFormatsKilobytesMegabytesAndGigabytes() {
    let en = Locale(identifier: "en")
    let zh = Locale(identifier: "zh-Hans")

    let enKB = AttachmentSizeFormatter.format(bytes: 1_500, locale: en)
    let zhKB = AttachmentSizeFormatter.format(bytes: 1_500, locale: zh)
    #expect(enKB.localizedCaseInsensitiveContains("kb"))
    #expect(zhKB.localizedCaseInsensitiveContains("kb"))

    let enMB = AttachmentSizeFormatter.format(bytes: 2_500_000, locale: en)
    let zhMB = AttachmentSizeFormatter.format(bytes: 2_500_000, locale: zh)
    #expect(enMB.contains("2.5"))
    #expect(enMB.contains("MB"))
    #expect(zhMB.contains("2.5"))
    #expect(zhMB.contains("MB"))

    let enGB = AttachmentSizeFormatter.format(bytes: 3_500_000_000, locale: en)
    let zhGB = AttachmentSizeFormatter.format(bytes: 3_500_000_000, locale: zh)
    #expect(enGB.contains("3.5"))
    #expect(enGB.contains("GB"))
    #expect(zhGB.contains("3.5"))
    #expect(zhGB.contains("GB"))
}

@Test func attachmentSizeFormatterClampsOverflowValuesSafely() {
    let en = Locale(identifier: "en")
    let maxInt64Formatted = AttachmentSizeFormatter.format(bytes: UInt64(Int64.max), locale: en)
    let maxUInt64Formatted = AttachmentSizeFormatter.format(bytes: UInt64.max, locale: en)

    #expect(!maxUInt64Formatted.isEmpty)
    #expect(maxUInt64Formatted == maxInt64Formatted)
}

@Test func indexedAttachmentItemFormatsLocalizedSizeAndClampsOverflow() {
    let item = IndexedAttachmentItem(
        messageId: "msg-1",
        accountId: "acc-1",
        partId: "1",
        filename: "report.pdf",
        contentType: "application/pdf",
        sizeBytes: 512,
        category: .pdfInvoice,
        senderName: "Alice",
        senderAddr: "alice@example.com",
        subject: "Report",
        messageDateTs: 1_767_168_000
    )

    let enFormatted = item.formattedSize(localeCode: "en")
    let zhFormatted = item.formattedSize(localeCode: "zh-Hans")
    #expect(enFormatted.localizedCaseInsensitiveContains("byte"))
    #expect(zhFormatted.contains("字节"))

    var hugeItem = item
    hugeItem.sizeBytes = UInt64.max
    #expect(hugeItem.formattedSize(localeCode: "en") == AttachmentSizeFormatter.format(bytes: UInt64(Int64.max), localeCode: "en"))
}
