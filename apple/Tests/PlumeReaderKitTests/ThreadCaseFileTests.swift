import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

@Test func threadCaseFileL10nEnAndZhParityAndPlaceholdersMatch() {
    let enKeys = Set(ThreadCaseFileL10n.enTable.keys)
    let zhKeys = Set(ThreadCaseFileL10n.zhHansTable.keys)

    #expect(!enKeys.isEmpty)
    #expect(enKeys == zhKeys)
    #expect(ThreadCaseFileL10n.allKeys == Array(enKeys).sorted())

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = ThreadCaseFileL10n.enTable[key]!
        let zhVal = ThreadCaseFileL10n.zhHansTable[key]!
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty EN value for \(key)")
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty ZH value for \(key)")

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

    #expect(ThreadCaseFileL10n.string("case_file.trigger.title", localeCode: "en") == "Case File")
    #expect(ThreadCaseFileL10n.string("case_file.trigger.title", localeCode: "zh-Hans") == "案卷 PDF")
}

private func makeCaseFileMessage(
    id: String,
    subject: String = "Vendor MSA Amendment #4",
    fromName: String? = nil,
    fromAddr: String,
    to: [EmailAddress] = [EmailAddress(name: "Legal Team", address: "legal@acme.io")],
    dateTs: Int64,
    snippet: String,
    hasAttachments: Bool = false,
    messageIdHeader: String? = nil
) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "work",
        folderPath: "INBOX",
        uid: 1,
        messageIdHeader: messageIdHeader ?? "<\(id)@acme.io>",
        threadId: "thread-msa-04",
        subject: subject,
        from: EmailAddress(name: fromName, address: fromAddr),
        to: to,
        dateTs: dateTs,
        snippet: snippet,
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: hasAttachments,
        needsReply: false
    )
}

private func makeCaseFileDetail(
    summary: MessageSummary,
    cc: [EmailAddress] = [],
    textBody: String,
    attachments: [AttachmentMeta] = []
) -> MessageDetail {
    MessageDetail(
        summary: summary,
        cc: cc,
        textBody: textBody,
        attachments: attachments
    )
}

@Test func buildDocumentOrdersChronologicallyAndFiltersSubset() {
    let m1 = makeCaseFileMessage(
        id: "msg-1",
        fromName: "Alice Lin",
        fromAddr: "alice@acme.io",
        dateTs: 1_767_200_000,
        snippet: "Initial redline attached."
    )
    let m2 = makeCaseFileMessage(
        id: "msg-2",
        fromName: "Bob Partner",
        fromAddr: "bob@vendor.com",
        dateTs: 1_767_203_600,
        snippet: "Counter-proposal on indemnity."
    )
    let m3 = makeCaseFileMessage(
        id: "msg-3",
        fromName: "Alice Lin",
        fromAddr: "alice@acme.io",
        dateTs: 1_767_207_200,
        snippet: "Final signed confirmation."
    )

    // Pass unsorted full list and verify chronological order
    let docAll = ThreadCaseFileEngine.buildDocument(
        messages: [m3, m1, m2],
        detailsById: [:],
        options: ThreadCaseFileOptions(caseTitle: "MSA Dispute Dossier"),
        nowTs: 1_767_210_000,
        localeCode: "en"
    )
    #expect(docAll.title == "MSA Dispute Dossier")
    #expect(docAll.entries.map(\.id) == ["msg-1", "msg-2", "msg-3"])
    #expect(docAll.entries.map(\.index) == [1, 2, 3])
    #expect(docAll.entries[0].bodyText == "Initial redline attached.")

    // Subset filtering (simulating user unchecking msg-2)
    let docSubset = ThreadCaseFileEngine.buildDocument(
        messages: [m3, m1],
        detailsById: [:],
        options: ThreadCaseFileOptions(),
        nowTs: 1_767_210_000,
        localeCode: "en"
    )
    #expect(docSubset.entries.map(\.id) == ["msg-1", "msg-3"])
    #expect(docSubset.entries.map(\.index) == [1, 2])
    #expect(docSubset.title == "Vendor MSA Amendment #4")
}

@Test func participantsAggregationSortingAndAttachmentManifest() {
    let m1 = makeCaseFileMessage(
        id: "m1",
        fromName: "Alice Lin",
        fromAddr: "alice@acme.io",
        dateTs: 1_000,
        snippet: "First",
        hasAttachments: true
    )
    let m2 = makeCaseFileMessage(
        id: "m2",
        fromName: "Bob Counsel",
        fromAddr: "bob@outside-law.org",
        dateTs: 2_000,
        snippet: "Second",
        hasAttachments: true
    )
    let m3 = makeCaseFileMessage(
        id: "m3",
        fromName: "Alice Lin",
        fromAddr: "ALICE@acme.io",
        dateTs: 3_000,
        snippet: "Third"
    )

    let d1 = makeCaseFileDetail(
        summary: m1,
        textBody: "See draft contract.",
        attachments: [
            AttachmentMeta(
                partId: "1.1",
                filename: "MSA_Draft_v1.pdf",
                contentType: "application/pdf",
                sizeBytes: 245_760,
                contentId: nil,
                isInline: false
            )
        ]
    )
    let d2 = makeCaseFileDetail(
        summary: m2,
        textBody: "Attached redline and invoice.",
        attachments: [
            AttachmentMeta(
                partId: "2.1",
                filename: "Redline_Comments.docx",
                contentType: "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
                sizeBytes: 98_304,
                contentId: nil,
                isInline: false
            ),
            AttachmentMeta(
                partId: "2.2",
                filename: "Fee_Schedule.xlsx",
                contentType: "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                sizeBytes: 42_100,
                contentId: nil,
                isInline: false
            ),
        ]
    )

    let doc = ThreadCaseFileEngine.buildDocument(
        messages: [m3, m2, m1],
        detailsById: ["m1": d1, "m2": d2],
        options: ThreadCaseFileOptions(includeParticipants: true, includeAttachments: true),
        nowTs: 5_000,
        localeCode: "en"
    )

    #expect(doc.participants.count == 2)
    #expect(doc.participants[0].email == "alice@acme.io")
    #expect(doc.participants[0].domain == "acme.io")
    #expect(doc.participants[0].messageCount == 2)
    #expect(doc.participants[0].isExternal == false)

    #expect(doc.participants[1].email == "bob@outside-law.org")
    #expect(doc.participants[1].domain == "outside-law.org")
    #expect(doc.participants[1].messageCount == 1)
    #expect(doc.participants[1].isExternal == true)

    #expect(doc.attachmentManifest.count == 3)
    #expect(doc.attachmentManifest[0].messageIndex == 1)
    #expect(doc.attachmentManifest[0].filename == "MSA_Draft_v1.pdf")
    #expect(doc.attachmentManifest[1].messageIndex == 2)
    #expect(doc.attachmentManifest[1].filename == "Redline_Comments.docx")
    #expect(doc.attachmentManifest[2].messageIndex == 2)
    #expect(doc.attachmentManifest[2].filename == "Fee_Schedule.xlsx")
}

@Test func redactPIIMasksSensitiveFieldsAndCountsHits() {
    let msg = makeCaseFileMessage(
        id: "m-pii",
        subject: "Escalation for client@partner.io",
        fromName: "Security Ops",
        fromAddr: "secops@acme.io",
        dateTs: 1_767_200_000,
        snippet: "Call +1 415 555 0199"
    )
    let detail = makeCaseFileDetail(
        summary: msg,
        textBody: """
        Please reach out to backup@vendor.org or call +86 138 0013 8000.
        Revoke leaked token sk-proj-abcdefghijklmnopqrstuvwxyz123456 immediately.
        """
    )

    let unredacted = ThreadCaseFileEngine.buildDocument(
        messages: [msg],
        detailsById: ["m-pii": detail],
        options: ThreadCaseFileOptions(redactPII: false),
        nowTs: 1_767_210_000,
        localeCode: "en"
    )
    #expect(unredacted.totalRedactionCount == 0)
    #expect(unredacted.html.contains("backup@vendor.org"))
    #expect(unredacted.html.contains("sk-proj-abcdefghijklmnopqrstuvwxyz123456"))

    let redacted = ThreadCaseFileEngine.buildDocument(
        messages: [msg],
        detailsById: ["m-pii": detail],
        options: ThreadCaseFileOptions(redactPII: true),
        nowTs: 1_767_210_000,
        localeCode: "en"
    )
    #expect(redacted.totalRedactionCount >= 4)
    #expect(redacted.entries[0].redactionCount == redacted.totalRedactionCount)
    #expect(!redacted.entries[0].subject.contains("client@partner.io"))
    #expect(!redacted.entries[0].bodyText.contains("backup@vendor.org"))
    #expect(!redacted.entries[0].bodyText.contains("138 0013 8000"))
    #expect(!redacted.entries[0].bodyText.contains("sk-proj-abcdefghijklmnopqrstuvwxyz123456"))
    #expect(redacted.entries[0].bodyText.contains("[REDACTED:EMAIL]"))
    #expect(redacted.entries[0].bodyText.contains("[REDACTED:PHONE]"))
    #expect(redacted.entries[0].bodyText.contains("[REDACTED:SECRET]"))
}

@Test func htmlEscapingPreventsXSSAndRemoteScriptInjection() {
    let xssSubject = #"<script>alert("xss")</script><img src=x onerror="fetch('https://evil.test')">"#
    let xssSender = #"Attacker <script>evil()</script>"#
    let xssBody = #"Hello <script>stealCookies()</script> & <iframe src="https://evil.test"></iframe>"#

    let msg = makeCaseFileMessage(
        id: "m-xss",
        subject: xssSubject,
        fromName: xssSender,
        fromAddr: "evil@attacker.test",
        dateTs: 1_767_200_000,
        snippet: xssBody
    )
    let detail = makeCaseFileDetail(
        summary: msg,
        textBody: xssBody,
        attachments: [
            AttachmentMeta(
                partId: "1",
                filename: #"<svg onload="alert(1)">.pdf"#,
                contentType: "application/pdf",
                sizeBytes: 1024,
                contentId: nil,
                isInline: false
            )
        ]
    )

    let doc = ThreadCaseFileEngine.buildDocument(
        messages: [msg],
        detailsById: ["m-xss": detail],
        options: ThreadCaseFileOptions(
            caseTitle: xssSubject,
            referenceNote: #"<script>note()</script>"#
        ),
        nowTs: 1_767_205_000,
        localeCode: "en"
    )

    let lowered = doc.html.lowercased()
    #expect(!lowered.contains("<script"))
    #expect(!lowered.contains("<iframe"))
    #expect(!lowered.contains("<img"))
    #expect(!lowered.contains("<svg"))
    #expect(!lowered.contains("href=\"http"))
    #expect(!lowered.contains("src=\"http"))
    #expect(!lowered.contains("url(http"))
    #expect(doc.html.contains("&lt;script&gt;alert(&quot;xss&quot;)&lt;/script&gt;"))
    #expect(ThreadCaseFileEngine.escapeHTML(#"a & b < c > "d" 'e'"#) == "a &amp; b &lt; c &gt; &quot;d&quot; &#39;e&#39;")

    // Template & CSS themselves must never contain any external http(s) URLs.
    let demo = ThreadCaseFileEngine.demoSampleThread(localeCode: "en")
    let cleanDoc = ThreadCaseFileEngine.buildDocument(
        messages: demo.messages,
        detailsById: demo.detailsById,
        options: ThreadCaseFileOptions(),
        nowTs: 1_767_205_000,
        localeCode: "en"
    )
    #expect(!cleanDoc.html.lowercased().contains("http://"))
    #expect(!cleanDoc.html.lowercased().contains("https://"))
    #expect(cleanDoc.html.contains("color-scheme: light only"))
}

@Test func presetsAndSectionTogglesAffectRenderedHTML() {
    let msg = makeCaseFileMessage(
        id: "m1",
        fromName: "Finance Desk",
        fromAddr: "finance@acme.io",
        dateTs: 1_767_200_000,
        snippet: "Approved reimbursement",
        hasAttachments: true
    )
    let detail = makeCaseFileDetail(
        summary: msg,
        textBody: "Invoice #8841 approved for ¥12,400.",
        attachments: [
            AttachmentMeta(
                partId: "1",
                filename: "Receipt_8841.pdf",
                contentType: "application/pdf",
                sizeBytes: 51_200,
                contentId: nil,
                isInline: false
            )
        ]
    )

    let legalDoc = ThreadCaseFileEngine.buildDocument(
        messages: [msg],
        detailsById: ["m1": detail],
        options: ThreadCaseFileOptions(
            preset: .legal,
            includeCover: true,
            includeTOC: true,
            includeParticipants: true,
            includeAttachments: true,
            includeHeaders: true
        ),
        nowTs: 1_767_205_000,
        localeCode: "en"
    )
    let briefingDoc = ThreadCaseFileEngine.buildDocument(
        messages: [msg],
        detailsById: ["m1": detail],
        options: ThreadCaseFileOptions(
            preset: .briefing,
            includeCover: false,
            includeTOC: false,
            includeParticipants: false,
            includeAttachments: false,
            includeHeaders: false
        ),
        nowTs: 1_767_205_000,
        localeCode: "en"
    )
    let reimbursementDoc = ThreadCaseFileEngine.buildDocument(
        messages: [msg],
        detailsById: ["m1": detail],
        options: ThreadCaseFileOptions(preset: .reimbursement),
        nowTs: 1_767_205_000,
        localeCode: "zh-Hans"
    )

    #expect(legalDoc.html.contains("preset-legal"))
    #expect(briefingDoc.html.contains("preset-briefing"))
    #expect(reimbursementDoc.html.contains("preset-reimbursement"))

    #expect(legalDoc.html.contains("<section class=\"cover-page\""))
    #expect(legalDoc.html.contains("<nav class=\"toc-section"))
    #expect(legalDoc.html.contains("<section class=\"participants-section"))
    #expect(legalDoc.html.contains("<section class=\"attachments-section"))
    #expect(legalDoc.html.contains("Message-ID"))

    #expect(!briefingDoc.html.contains("<section class=\"cover-page\""))
    #expect(!briefingDoc.html.contains("<nav class=\"toc-section"))
    #expect(!briefingDoc.html.contains("<section class=\"participants-section"))
    #expect(!briefingDoc.html.contains("<section class=\"attachments-section"))
    #expect(!briefingDoc.html.contains("Message-ID"))
    #expect(briefingDoc.html.contains("compact-banner"))

    #expect(reimbursementDoc.html.contains("财务报销凭证"))
}

@Test func sanitizeFilenameBlocksTraversalControlCharsAndPreservesUnicode() {
    let hostile = "../../etc/passwd\u{0000}\r\n:claim*?<test>|"
    let sanitized = ThreadCaseFileEngine.sanitizeFilename(title: hostile)
    #expect(!sanitized.contains("/"))
    #expect(!sanitized.contains("\\"))
    #expect(!sanitized.contains(".."))
    #expect(!sanitized.contains("\0"))
    #expect(sanitized.hasSuffix(".pdf"))

    let emptyResult = ThreadCaseFileEngine.sanitizeFilename(title: "   ../..   ")
    #expect(emptyResult == "case-file.pdf")

    let longUnicode = String(repeating: "案卷归档测试😊", count: 40)
    let truncated = ThreadCaseFileEngine.sanitizeFilename(title: longUnicode)
    #expect(truncated.hasSuffix(".pdf"))
    #expect(truncated.count <= 124)

    let demo = ThreadCaseFileEngine.demoSampleThread(localeCode: "zh-Hans")
    #expect(demo.messages.count >= 3)
    #expect(demo.detailsById.count == demo.messages.count)
}

@Test func htmlBodyFallbackAndMarkdownSummaryWorkWithoutTextBody() {
    let msg = makeCaseFileMessage(
        id: "m-html",
        subject: "HTML Only Notice",
        fromName: "Vendor Billing",
        fromAddr: "billing@vendor.io",
        dateTs: 1_767_200_000,
        snippet: "Fallback snippet"
    )
    let detail = MessageDetail(
        summary: msg,
        cc: [],
        textBody: "   ",
        htmlBody: "<p>Invoice <b>#9912</b> ready.</p><script>bad()</script><p>Due Friday.</p>"
    )

    let doc = ThreadCaseFileEngine.buildDocument(
        messages: [msg],
        detailsById: ["m-html": detail],
        options: ThreadCaseFileOptions(preset: .reimbursement),
        nowTs: 1_767_205_000,
        localeCode: "en"
    )
    #expect(doc.entries.count == 1)
    #expect(doc.entries[0].bodyText.contains("Invoice #9912 ready."))
    #expect(doc.entries[0].bodyText.contains("Due Friday."))
    #expect(!doc.entries[0].bodyText.contains("bad()"))

    let md = ThreadCaseFileEngine.renderMarkdownSummary(document: doc, localeCode: "en")
    #expect(md.contains("# HTML Only Notice"))
    #expect(md.contains("[01] HTML Only Notice"))
    #expect(md.contains("Invoice #9912 ready."))
}
