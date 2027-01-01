import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumeReaderKit

// MARK: - Test Fixtures

private func makeAttachment(
    partId: String = "1.2",
    filename: String,
    contentType: String = "application/pdf",
    sizeBytes: UInt64 = 42_000,
    isInline: Bool = false
) throws -> AttachmentMeta {
    let payload: [String: Any] = [
        "part_id": partId,
        "filename": filename,
        "content_type": contentType,
        "size_bytes": sizeBytes,
        "is_inline": isInline,
    ]
    let data = try JSONSerialization.data(withJSONObject: payload)
    return try JSONDecoder().decode(AttachmentMeta.self, from: data)
}

private func makeSummary(
    id: String = "msg-1",
    subject: String = "Q4 Invoice & Receipt",
    from: EmailAddress = EmailAddress(name: "Alice Chen", address: "alice@example.com"),
    to: [EmailAddress] = [EmailAddress(name: "Bob", address: "bob@example.com")],
    dateTs: Int64 = 1_798_624_800, // 2026-12-30T10:00:00Z
    snippet: String = "Please find attached the Q4 invoice.",
    messageIdHeader: String? = "<msg-1@example.com>"
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "acc-1",
        folderPath: "INBOX",
        uid: 101,
        messageIdHeader: messageIdHeader,
        threadId: "thread-1",
        subject: subject,
        from: from,
        to: to,
        dateTs: dateTs,
        snippet: snippet,
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false
    )
}

private func makeDetail(
    summary: MessageSummary = makeSummary(),
    cc: [EmailAddress] = [],
    inReplyTo: String? = nil,
    references: [String] = [],
    textBody: String = "Hello Bob,\n\nAttached is the Q4 invoice.\n\nBest,\nAlice",
    htmlBody: String? = nil,
    sanitizedHtml: String? = nil,
    attachments: [AttachmentMeta] = []
) -> MessageDetail {
    MessageDetail(
        summary: summary,
        cc: cc,
        inReplyTo: inReplyTo,
        references: references,
        textBody: textBody,
        htmlBody: htmlBody,
        sanitizedHtml: sanitizedHtml,
        attachments: attachments
    )
}

// MARK: - Format Metadata Tests

@Test func exportFormatExtensionsAndUTTypes() {
    #expect(MessageExportFormat.pdf.fileExtension == "pdf")
    #expect(MessageExportFormat.markdown.fileExtension == "md")
    #expect(MessageExportFormat.eml.fileExtension == "eml")
    #expect(MessageExportFormat.pdf.utTypeIdentifier == "com.adobe.pdf")
    #expect(MessageExportFormat.markdown.utTypeIdentifier == "net.daringfireball.markdown")
    #expect(MessageExportFormat.eml.utTypeIdentifier == "com.apple.mail.email")
    #expect(MessageExportFormat.allCases.count == 3)
}

// MARK: - Filename Sanitization Tests

@Test func sanitizeFilenameNeutralizesTraversalAndHostileChars() {
    let traversal = MessageExportHelper.sanitizeFilename(subject: "../../etc/passwd", extension: "pdf")
    #expect(!traversal.contains("/"))
    #expect(!traversal.contains("\\"))
    #expect(!traversal.contains(".."))
    #expect(!traversal.hasPrefix("."))
    #expect(traversal == "etc passwd.pdf")

    let hostile = MessageExportHelper.sanitizeFilename(
        subject: "Re: Q4/2026\\Budget: \"Final\" *Draft*? <v1>|ok",
        extension: ".md"
    )
    for bad in ["/", "\\", ":", "\"", "*", "?", "<", ">", "|"] {
        #expect(!hostile.contains(bad))
    }
    #expect(hostile.hasSuffix(".md"))
    #expect(!hostile.hasSuffix("..md"))
    #expect(hostile == "Re Q4 2026 Budget Final Draft v1 ok.md")

    let controlChars = MessageExportHelper.sanitizeFilename(
        subject: "Hello\r\nWorld\t\0Test",
        extension: "eml"
    )
    #expect(!controlChars.contains("\r"))
    #expect(!controlChars.contains("\n"))
    #expect(!controlChars.contains("\0"))
    #expect(controlChars == "Hello World Test.eml")
}

@Test func sanitizeFilenameGuardsEmptyDotsAndTruncatesUnicodeSafely() {
    #expect(MessageExportHelper.sanitizeFilename(subject: "", extension: "pdf") == "message.pdf")
    #expect(MessageExportHelper.sanitizeFilename(subject: "   ", extension: "pdf") == "message.pdf")
    #expect(MessageExportHelper.sanitizeFilename(subject: ".", extension: "md") == "message.md")
    #expect(MessageExportHelper.sanitizeFilename(subject: "..", extension: "eml") == "message.eml")
    #expect(MessageExportHelper.sanitizeFilename(subject: "...", extension: "pdf") == "message.pdf")

    let longCJK = String(repeating: "发票报销", count: 50) // 200 CJK characters
    let sanitized = MessageExportHelper.sanitizeFilename(subject: longCJK, extension: "pdf", maxStemLength: 120)
    #expect(sanitized.hasSuffix(".pdf"))
    let stem = String(sanitized.dropLast(4))
    #expect(stem.count == 120)
    #expect(stem == String(longCJK.prefix(120)))
}

// MARK: - Header Sanitization & RFC 2047 Tests

@Test func sanitizeHeaderValuePreventsCRLFInjection() {
    let hostile = "Invoice ready\r\nBcc: evil@attacker.example\nX-Injected: 1\0"
    let sanitized = MessageExportHelper.sanitizeHeaderValue(hostile)
    #expect(!sanitized.contains("\r"))
    #expect(!sanitized.contains("\n"))
    #expect(!sanitized.contains("\0"))
    #expect(sanitized == "Invoice ready Bcc: evil@attacker.example X-Injected: 1")
}

@Test func encodeRFC2047PassthroughASCIIAndChunksCJK() {
    let ascii = MessageExportHelper.encodeRFC2047IfNeeded("Quarterly Report 2026")
    #expect(ascii == "Quarterly Report 2026")

    let injectedAscii = MessageExportHelper.encodeRFC2047IfNeeded("Hello\r\nBcc: evil@x.com")
    #expect(!injectedAscii.contains("\r"))
    #expect(!injectedAscii.contains("\n"))

    let cjkLong = String(repeating: "重要会议纪要与报销单据确认", count: 5)
    let encoded = MessageExportHelper.encodeRFC2047IfNeeded(cjkLong)
    #expect(encoded.contains("=?UTF-8?B?"))
    #expect(encoded.contains("?="))

    // Each folded line must respect the 75-character RFC 2047 encoded-word ceiling.
    let lines = encoded.components(separatedBy: "\r\n ")
    #expect(lines.count > 1)
    var decodedBytes = Data()
    for word in lines {
        #expect(word.hasPrefix("=?UTF-8?B?"))
        #expect(word.hasSuffix("?="))
        #expect(word.count <= 75)
        let b64 = String(word.dropFirst(10).dropLast(2))
        let chunkData = Data(base64Encoded: b64)
        #expect(chunkData != nil)
        if let chunkData {
            decodedBytes.append(chunkData)
        }
    }
    #expect(String(data: decodedBytes, encoding: .utf8) == cjkLong)
}

// MARK: - Date & HTML Stripping Tests

@Test func formatRFC2822DateIsDeterministicUTC() {
    // 2026-12-30T10:00:00Z = 1798624800
    let formatted = MessageExportHelper.formatRFC2822Date(timestamp: 1_798_624_800)
    #expect(formatted == "Wed, 30 Dec 2026 10:00:00 +0000")
}

@Test func stripHTMLToPlainTextRemovesScriptsStylesAndDecodesEntities() {
    let html = """
    <html>
      <head>
        <style>body { color: red; }</style>
        <script>alert("xss")</script>
      </head>
      <body>
        <h1>Hello &amp; Welcome</h1>
        <p>Price is &lt;$100&gt; for &quot;Pro&quot; &amp; &#39;Team&#39;.<br/>Line&nbsp;2</p>
        <div>Footer</div>
      </body>
    </html>
    """
    let plain = MessageExportHelper.stripHTMLToPlainText(html)
    #expect(!plain.contains("color: red"))
    #expect(!plain.contains("alert"))
    #expect(plain.contains("Hello & Welcome"))
    #expect(plain.contains("Price is <$100> for \"Pro\" & 'Team'."))
    #expect(plain.contains("Line 2"))
    #expect(plain.contains("Footer"))
}

// MARK: - Markdown Export Tests

@Test func renderMarkdownIncludesYAMLFrontmatterEscapingLabelsFallbackAndThread() throws {
    let att = try makeAttachment(filename: "invoice-q4.pdf", contentType: "application/pdf", sizeBytes: 12_800)
    let summary = makeSummary(
        id: "msg-2",
        subject: "Invoice \"Q4\" \\ Final: Review",
        dateTs: 1_798_624_800,
        snippet: "Latest reply snippet."
    )
    let earlier = makeSummary(
        id: "msg-1",
        subject: "Invoice \"Q4\" \\ Final: Review",
        from: EmailAddress(name: "Bob", address: "bob@example.com"),
        dateTs: 1_798_621_200,
        snippet: "Earlier question about line items."
    )
    let detail = makeDetail(
        summary: summary,
        cc: [EmailAddress(name: "Finance", address: "finance@example.com")],
        textBody: "   ", // blank -> must fall back to HTML stripping
        sanitizedHtml: "<p>Total due: <strong>$420</strong> &amp; tax.</p>",
        attachments: [att]
    )

    let md = MessageExportHelper.renderMarkdown(
        detail: detail,
        labels: ["Finance", "Q4:2026"],
        threadMessages: [summary, earlier],
        includeThread: true
    )

    #expect(md.hasPrefix("---\n"))
    #expect(md.contains("subject: \"Invoice \\\"Q4\\\" \\\\ Final: Review\""))
    #expect(md.contains("from: \"Alice Chen <alice@example.com>\""))
    #expect(md.contains("date: \"2026-12-30T10:00:00Z\""))
    #expect(md.contains("message_id: \"<msg-1@example.com>\""))
    #expect(md.contains("labels:\n  - \"Finance\"\n  - \"Q4:2026\""))
    #expect(md.contains("Total due: $420 & tax."))
    #expect(md.contains("## Attachments"))
    #expect(md.contains("`invoice-q4.pdf`"))
    #expect(md.contains("## Thread"))

    // Chronological order: earlier message must appear before latest message in ## Thread.
    let earlierRange = try #require(md.range(of: "Earlier question about line items."))
    let latestRange = try #require(md.range(of: "Latest reply snippet."))
    #expect(earlierRange.lowerBound < latestRange.lowerBound)
}

// MARK: - EML Export Tests

@Test func renderEMLSinglePartPlainTextRoundTripAndNoHeaderInjection() throws {
    let summary = makeSummary(
        subject: "Hi\r\nBcc: evil@attacker.com",
        from: EmailAddress(name: "Alice\r\nX-Evil: yes", address: "alice@example.com"),
        messageIdHeader: "<id-1@example.com>\r\nInjected: bad"
    )
    let bodyText = "Hello UTF-8 世界!\nSecond line."
    let detail = makeDetail(
        summary: summary,
        inReplyTo: "<parent@example.com>\r\nFake: header",
        references: ["<ref1@example.com>", "<ref2@example.com>\nEvil: 1"],
        textBody: bodyText,
        htmlBody: nil,
        sanitizedHtml: nil
    )

    let eml = MessageExportHelper.renderEML(detail: detail)
    #expect(eml.contains("\r\n"))
    #expect(!eml.contains("\r\nBcc:"))
    #expect(!eml.contains("\r\nX-Evil:"))
    #expect(!eml.contains("\r\nInjected:"))
    #expect(!eml.contains("\r\nFake:"))
    #expect(!eml.contains("\r\nEvil:"))
    #expect(eml.contains("MIME-Version: 1.0\r\n"))
    #expect(eml.contains("Content-Type: text/plain; charset=\"utf-8\"\r\n"))
    #expect(eml.contains("Content-Transfer-Encoding: base64\r\n"))
    #expect(!eml.contains("multipart/alternative"))

    // Decode base64 body back to exact original UTF-8 text.
    let sections = eml.components(separatedBy: "\r\n\r\n")
    #expect(sections.count >= 2)
    let encodedBody = sections[1].trimmingCharacters(in: .whitespacesAndNewlines)
    let decoded = try #require(Data(base64Encoded: encodedBody, options: .ignoreUnknownCharacters))
    #expect(String(data: decoded, encoding: .utf8) == bodyText)
}

@Test func renderEMLMultipartAlternativeWhenHTMLPresent() throws {
    let summary = makeSummary(id: "msg/unsafe:42", subject: "周报 Summary")
    let plain = "Plain version 文本"
    let html = "<p>HTML version <strong>文本</strong></p>"
    let detail = makeDetail(
        summary: summary,
        textBody: plain,
        sanitizedHtml: html
    )

    let eml = MessageExportHelper.renderEML(detail: detail)
    #expect(eml.contains("Content-Type: multipart/alternative; boundary=\"----=_PlumeMail_Alt_msgunsafe42\""))
    #expect(eml.contains("Subject: =?UTF-8?B?"))
    #expect(eml.contains("--=----") == false)
    #expect(eml.contains("------=_PlumeMail_Alt_msgunsafe42\r\n"))
    #expect(eml.contains("------=_PlumeMail_Alt_msgunsafe42--\r\n"))

    let expectedPlainB64 = Data(plain.utf8).base64EncodedString(options: [
        .lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed,
    ])
    let expectedHtmlB64 = Data(html.utf8).base64EncodedString(options: [
        .lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed,
    ])
    #expect(eml.contains(expectedPlainB64))
    #expect(eml.contains(expectedHtmlB64))
}

// MARK: - Printable Light-Paper HTML Tests

@Test func renderPrintableHTMLEscapesHeaderXSSUsesLightPaperAndOmitsScripts() throws {
    let hostileAtt = try makeAttachment(filename: "<img src=x onerror=alert(1)>.pdf", sizeBytes: 2048)
    let summary = makeSummary(
        subject: "<script>alert('subj')</script> & Invoice",
        from: EmailAddress(name: "<b>Evil</b>", address: "evil@example.com"),
        to: [EmailAddress(name: "Bob \"Admin\"", address: "bob@example.com")]
    )
    let detail = makeDetail(
        summary: summary,
        textBody: "Safe <script>body</script> text",
        sanitizedHtml: nil,
        attachments: [hostileAtt]
    )

    let html = MessageExportHelper.renderPrintableHTML(
        detail: detail,
        labels: ["<script>lbl</script>"],
        localeCode: "en"
    )

    #expect(html.hasPrefix("<!DOCTYPE html>"))
    #expect(html.contains("color-scheme: light only;"))
    #expect(html.contains("background: #ffffff;"))
    #expect(html.contains("color: #1c1917;"))
    #expect(html.contains("@media print"))
    #expect(!html.lowercased().contains("<script"))
    #expect(html.contains("&lt;script&gt;alert(&#39;subj&#39;)&lt;/script&gt; &amp; Invoice"))
    #expect(html.contains("&lt;b&gt;Evil&lt;/b&gt;"))
    #expect(html.contains("&lt;img src=x onerror=alert(1)&gt;.pdf"))
    #expect(html.contains("&lt;script&gt;lbl&lt;/script&gt;"))
    #expect(html.contains("Safe &lt;script&gt;body&lt;/script&gt; text"))
}

@Test func renderPrintableHTMLSupportsChineseLabelsAndStripsResidualScripts() {
    let detail = makeDetail(
        sanitizedHtml: "<p>正文内容</p><script>alert(1)</script>"
    )
    let html = MessageExportHelper.renderPrintableHTML(
        detail: detail,
        labels: ["财务"],
        localeCode: "zh-Hans"
    )
    #expect(html.contains("lang=\"zh-Hans\""))
    #expect(html.contains("<th>发件人</th>"))
    #expect(html.contains("<th>收件人</th>"))
    #expect(html.contains("<th>日期</th>"))
    #expect(html.contains("<th>标签</th>"))
    #expect(html.contains("<p>正文内容</p>"))
    #expect(!html.lowercased().contains("<script"))
}

@Test func renderPrintableHTMLHidesBlockedRemoteImagesUnlessAllowed() {
    let detail = makeDetail(
        sanitizedHtml: "<p>Hello</p><img data-plume-blocked-src=\"https://tracker.example/pixel.png\" />"
    )

    let blockedHTML = MessageExportHelper.renderPrintableHTML(
        detail: detail,
        localeCode: "en",
        allowRemote: false
    )
    #expect(blockedHTML.contains("img[data-plume-blocked-src] { display: none !important; }"))

    let allowedHTML = MessageExportHelper.renderPrintableHTML(
        detail: detail,
        localeCode: "en",
        allowRemote: true
    )
    #expect(!allowedHTML.contains("img[data-plume-blocked-src]"))
}
