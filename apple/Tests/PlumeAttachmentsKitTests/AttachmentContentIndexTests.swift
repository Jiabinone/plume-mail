import CoreGraphics
import CoreText
import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeAttachmentsKit

// MARK: - Helpers

private func makeInMemoryPDF(pages: [[String]]) -> Data {
    let data = NSMutableData()
    var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
    guard let consumer = CGDataConsumer(data: data as CFMutableData),
          let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
        return Data()
    }

    let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
    for pageLines in pages {
        context.beginPDFPage(nil)
        var y: CGFloat = 720
        for line in pageLines {
            let attrs: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): font
            ]
            let attrString = NSAttributedString(string: line, attributes: attrs)
            let ctLine = CTLineCreateWithAttributedString(attrString)
            context.textPosition = CGPoint(x: 56, y: y)
            CTLineDraw(ctLine, context)
            y -= 20
        }
        context.endPDFPage()
    }
    context.closePDF()
    return data as Data
}

private func makeTempStoreURL(_ name: String = UUID().uuidString) -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("plume-attachment-index-tests-\(name)", isDirectory: true)
        .appendingPathComponent("index.json")
}

private func makeTestAttachment(
    messageId: String = "msg-1",
    partId: String = "part-1",
    filename: String = "Invoice.pdf",
    contentType: String = "application/pdf",
    sizeBytes: UInt64 = 2048,
    category: AttachmentCategory = .pdfInvoice
) -> IndexedAttachmentItem {
    IndexedAttachmentItem(
        messageId: messageId,
        accountId: "acct-1",
        partId: partId,
        filename: filename,
        contentType: contentType,
        sizeBytes: sizeBytes,
        category: category,
        senderName: "Finance Team",
        senderAddr: "billing@example.com",
        subject: "Monthly Statement",
        messageDateTs: 1_770_000_000
    )
}

// MARK: - Localization Parity Tests

@Test func attachmentContentIndexL10nHasCompleteEnAndZhHansParity() {
    let enKeys = Set(AttachmentContentIndexL10n.enTable.keys)
    let zhKeys = Set(AttachmentContentIndexL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        #expect(!(AttachmentContentIndexL10n.enTable[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!(AttachmentContentIndexL10n.zhHansTable[key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    #expect(AttachmentContentIndexL10n.resolvedLocaleCode(from: "zh_CN") == "zh-Hans")
    #expect(AttachmentContentIndexL10n.resolvedLocaleCode(from: "zh-Hans-CN") == "zh-Hans")
    #expect(AttachmentContentIndexL10n.resolvedLocaleCode(from: "en_US") == "en")
    #expect(AttachmentContentIndexL10n.string("attachment_index.toggle.content", localeCode: "en") == "Content")
    #expect(AttachmentContentIndexL10n.string("attachment_index.toggle.content", localeCode: "zh-Hans") == "搜正文")
}

// MARK: - Extractor Tests

@Test func supportedTypeDetectionCoversDocumentsAndImagesAndRejectsBinaries() {
    #expect(AttachmentContentExtractor.isSupported(filename: "Receipt.PDF", contentType: "application/pdf"))
    #expect(AttachmentContentExtractor.isSupported(filename: "notes.md", contentType: "text/markdown"))
    #expect(AttachmentContentExtractor.isSupported(filename: "data.csv", contentType: "text/csv"))
    #expect(AttachmentContentExtractor.isSupported(filename: "config.yaml", contentType: "application/x-yaml"))
    #expect(AttachmentContentExtractor.isSupported(filename: "report.html", contentType: "text/html"))
    #expect(AttachmentContentExtractor.isSupported(filename: "payload.json", contentType: "application/json"))
    #expect(AttachmentContentExtractor.isSupported(filename: "memo.rtf", contentType: "application/rtf"))
    #expect(AttachmentContentExtractor.isSupported(filename: "README", contentType: "text/plain; charset=utf-8"))
    #expect(AttachmentContentExtractor.isSupported(filename: "photo.png", contentType: "image/png"))

    #expect(!AttachmentContentExtractor.isSupported(filename: "movie.mp4", contentType: "video/mp4"))
    #expect(!AttachmentContentExtractor.isSupported(filename: "archive.zip", contentType: "application/zip"))
    #expect(!AttachmentContentExtractor.isSupported(filename: "installer.exe", contentType: "application/x-msdownload"))
    #expect(!AttachmentContentExtractor.isSupported(filename: "script.sh", contentType: "application/x-sh"))
}

@Test func multiPagePDFExtractionExtractsTextAndHonorsPageLimit() {
    let pdfData = makeInMemoryPDF(pages: [
        ["Acme Cloud Invoice INV-2026-4419", "Amount Due: $1,280.00 USD"],
        ["Master Services Agreement", "Section 9.2: Termination for convenience with 30 days notice."],
        ["Page Three Addendum", "Signed by Authorized Officer"]
    ])
    #expect(!pdfData.isEmpty)

    let full = AttachmentContentExtractor.extract(
        data: pdfData,
        filename: "Acme-Contract.pdf",
        contentType: "application/pdf"
    )
    #expect(full.status == .indexed)
    #expect(full.pageCount == 3)
    #expect(full.text.contains("INV-2026-4419"))
    #expect(full.text.contains("Termination for convenience"))
    #expect(full.text.contains("Page Three Addendum"))

    let capped = AttachmentContentExtractor.extract(
        data: pdfData,
        filename: "Acme-Contract.pdf",
        contentType: "application/pdf",
        maxPdfPages: 2
    )
    #expect(capped.status == .indexed)
    #expect(capped.pageCount == 3)
    #expect(capped.text.contains("Termination for convenience"))
    #expect(!capped.text.contains("Page Three Addendum"))
}

@Test func blankPDFReportsNoTextAndCorruptPDFNeverCrashes() {
    let blankPDF = makeInMemoryPDF(pages: [[]])
    let blankResult = AttachmentContentExtractor.extract(
        data: blankPDF,
        filename: "scan-only.pdf",
        contentType: "application/pdf"
    )
    #expect(blankResult.status == .noText)
    #expect(blankResult.pageCount == 1)
    #expect(blankResult.text.isEmpty)

    let corruptPDF = Data([0x25, 0x50, 0x44, 0x46, 0xFF, 0x00, 0xFE, 0x10])
    let corruptResult = AttachmentContentExtractor.extract(
        data: corruptPDF,
        filename: "broken.pdf",
        contentType: "application/pdf"
    )
    #expect(corruptResult.status == .failed)
    #expect(corruptResult.text.isEmpty)
}

@Test func htmlStripsScriptsStylesAndDecodesEntities() {
    let html = """
    <html>
      <head>
        <style>body { color: red; } .hidden { display: none; }</style>
        <script>alert("secret_js_token");</script>
      </head>
      <body>
        <h1>Q1 Expense &amp; Travel Summary</h1>
        <p>Total &lt;budget&gt;: &quot;$450&quot; &nbsp; Approved&#39;s note: 差旅报销单</p>
      </body>
    </html>
    """
    let result = AttachmentContentExtractor.extract(
        data: Data(html.utf8),
        filename: "summary.html",
        contentType: "text/html"
    )
    #expect(result.status == .indexed)
    #expect(!result.text.contains("secret_js_token"))
    #expect(!result.text.contains("display: none"))
    #expect(result.text.contains("Q1 Expense & Travel Summary"))
    #expect(result.text.contains("Total <budget>: \"$450\""))
    #expect(result.text.contains("Approved's note: 差旅报销单"))
}

@Test func textExtractionHandlesUtf8TruncatesOverCapAndRejectsOversizedOrBinaryData() {
    let oversized = Data(count: 128)
    let tooLarge = AttachmentContentExtractor.extract(
        data: oversized,
        filename: "huge.txt",
        contentType: "text/plain",
        maxInputBytes: 64
    )
    #expect(tooLarge.status == .skippedTooLarge)
    #expect(tooLarge.text.isEmpty)

    let longText = String(repeating: "A", count: 500)
    let capped = AttachmentContentExtractor.extract(
        data: Data(longText.utf8),
        filename: "long.md",
        contentType: "text/markdown",
        maxExtractedChars: 120
    )
    #expect(capped.status == .indexed)
    #expect(capped.text.count == 120)

    let binaryWithNul = Data([0x48, 0x65, 0x00, 0x80, 0xFF, 0x00])
    let binaryResult = AttachmentContentExtractor.extract(
        data: binaryWithNul,
        filename: "weird.txt",
        contentType: "text/plain"
    )
    #expect(binaryResult.status == .failed || binaryResult.status == .noText)
    #expect(binaryResult.text.isEmpty)
}

// MARK: - Store & Search Tests

@Test func storePersistsRecordsAndComputesStatsAcrossReloads() throws {
    let url = makeTempStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    let store1 = AttachmentContentIndexStore(storageURL: url)
    store1.upsert(AttachmentContentRecord(
        id: "m1::p1",
        filename: "invoice.pdf",
        contentType: "application/pdf",
        extractedText: "Invoice INV-2026-4419 Total $49.00",
        pageCount: 1,
        status: .indexed
    ))
    store1.upsert(AttachmentContentRecord(
        id: "m2::p1",
        filename: "scan.pdf",
        contentType: "application/pdf",
        extractedText: "",
        pageCount: 2,
        status: .noText
    ))
    store1.flush()

    let store2 = AttachmentContentIndexStore(storageURL: url)
    let loaded = store2.record(for: "m1::p1")
    #expect(loaded?.extractedText == "Invoice INV-2026-4419 Total $49.00")
    #expect(loaded?.pageCount == 1)
    #expect(store2.stats() == AttachmentIndexStats(
        indexedCount: 1,
        noTextCount: 1,
        totalCharacters: "Invoice INV-2026-4419 Total $49.00".count
    ))

    store2.remove(id: "m2::p1")
    store2.flush()
    let store3 = AttachmentContentIndexStore(storageURL: url)
    #expect(store3.record(for: "m2::p1") == nil)
    #expect(store3.stats().noTextCount == 0)
}

@Test func searchSupportsMultiTokenAndCjkWithSafeCenteredHighlightRanges() {
    let url = makeTempStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }

    let prefix = String(repeating: "Context header clause before match. ", count: 5)
    let body = "\(prefix)Agreement allows termination for convenience upon 30 days notice. 差旅报销审批单编号 BX-8842 已归档。"
    let store = AttachmentContentIndexStore(storageURL: url)
    store.upsert(AttachmentContentRecord(
        id: "contract::1",
        filename: "MSA.pdf",
        contentType: "application/pdf",
        extractedText: body,
        pageCount: 4,
        status: .indexed
    ))
    store.upsert(AttachmentContentRecord(
        id: "receipt::1",
        filename: "receipt.txt",
        contentType: "text/plain",
        extractedText: "Cloud hosting renewal $99",
        status: .indexed
    ))

    // Case-insensitive multi-token AND match
    let enMatches = store.search(query: "TERMINATION convenience")
    #expect(enMatches.count == 1)
    let match = enMatches["contract::1"]
    #expect(match != nil)
    if let match {
        #expect(match.snippet.count <= 160)
        let range = match.highlightRange()
        #expect(range != nil)
        if let range {
            let highlighted = String(match.snippet[range]).lowercased()
            #expect(highlighted == "termination" || highlighted == "convenience")
        }
    }

    // CJK exact search & `among` scoping
    let cjkMatches = store.search(query: "差旅报销", among: Set(["contract::1"]))
    #expect(cjkMatches.count == 1)
    if let cjkMatch = cjkMatches["contract::1"], let range = cjkMatch.highlightRange() {
        #expect(String(cjkMatch.snippet[range]) == "差旅报销")
    }

    let emptyScoped = store.search(query: "差旅报销", among: Set(["receipt::1"]))
    #expect(emptyScoped.isEmpty)
}

@Test func demoStorageURLAndSeedingStayIsolatedFromProduction() {
    let prodURL = AttachmentContentIndexStore.defaultStorageURL(
        environment: [:],
        isDemoMode: false,
        commandLineArguments: ["PlumeApp"]
    )
    let demoURL = AttachmentContentIndexStore.defaultStorageURL(
        environment: [:],
        isDemoMode: true,
        commandLineArguments: ["PlumeApp"]
    )
    #expect(prodURL.lastPathComponent == "attachment-content-index.json")
    #expect(demoURL.lastPathComponent == "attachment-content-index-demo.json")
    #expect(prodURL != demoURL)

    let customHomeURL = AttachmentContentIndexStore.defaultStorageURL(
        environment: ["PLUME_HOME": "/tmp/plume-custom-home"],
        isDemoMode: true,
        commandLineArguments: ["PlumeApp", "--demo"]
    )
    #expect(customHomeURL.path == "/tmp/plume-custom-home/attachment-content-index-demo.json")

    let testURL = makeTempStoreURL()
    defer { try? FileManager.default.removeItem(at: testURL.deletingLastPathComponent()) }
    let store = AttachmentContentIndexStore(storageURL: testURL)
    let items = [
        makeTestAttachment(messageId: "m-stripe", partId: "stripe-receipt-pdf", filename: "Stripe-Receipt-2026-12.pdf"),
        makeTestAttachment(messageId: "m-cloud", partId: "cloudops-invoice-pdf", filename: "CloudOps-Q1-Invoice-2026.pdf"),
    ]

    // Must not seed when not in demo mode
    #expect(store.seedDemoExcerptsIfEmpty(for: items, isDemoMode: false) == 0)
    #expect(store.stats().indexedCount == 0)

    // Seeds in demo mode once
    let seeded = store.seedDemoExcerptsIfEmpty(for: items, isDemoMode: true)
    #expect(seeded == 2)
    #expect(!store.search(query: "INV-2026").isEmpty)
    #expect(!store.search(query: "termination for convenience").isEmpty)
    #expect(!store.search(query: "差旅报销").isEmpty)

    // Idempotent when already non-empty
    #expect(store.seedDemoExcerptsIfEmpty(for: items, isDemoMode: true) == 0)
}

@Test func rtfExtractionAndEmojiUtf16HighlightRangesRemainSafe() {
    let rtf = #"{\rtf1\ansi{\fonttbl\f0 Helvetica;}Invoice \b INV-2026-9901\b0\par Total: $88.00}"#
    let rtfResult = AttachmentContentExtractor.extract(
        data: Data(rtf.utf8),
        filename: "memo.rtf",
        contentType: "application/rtf"
    )
    #expect(rtfResult.status == .indexed)
    #expect(rtfResult.text.contains("INV-2026-9901"))
    #expect(!rtfResult.text.contains("Helvetica"))

    let url = makeTempStoreURL()
    defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
    let store = AttachmentContentIndexStore(storageURL: url)
    store.upsert(AttachmentContentRecord(
        id: "emoji::1",
        filename: "notes.txt",
        contentType: "text/plain",
        extractedText: "🧾✨ Receipt prefix before 🚀 INV-2026-8888 approved for reimbursement ✅",
        status: .indexed
    ))

    let matches = store.search(query: "INV-2026-8888")
    #expect(matches.count == 1)
    if let match = matches["emoji::1"], let range = match.highlightRange() {
        #expect(String(match.snippet[range]) == "INV-2026-8888")
    } else {
        Issue.record("Expected valid UTF-16 highlight range around emoji prefix")
    }
}
