import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeAttachmentsKit

@Suite("Nested .eml Safe Viewer & Extractor")
struct NestedEmlViewerTests {
    @Test func detectsNestedEmlAttachments() {
        #expect(NestedEmlViewerEngine.isNestedEmlAttachment(filename: "forwarded.eml", contentType: "application/octet-stream"))
        #expect(NestedEmlViewerEngine.isNestedEmlAttachment(filename: "EVIDENCE.EML", contentType: "text/plain"))
        #expect(NestedEmlViewerEngine.isNestedEmlAttachment(filename: "attached-msg", contentType: "message/rfc822"))
        #expect(NestedEmlViewerEngine.isNestedEmlAttachment(filename: "attached-msg", contentType: "Message/RFC822; name=\"thread.eml\""))
        #expect(NestedEmlViewerEngine.isNestedEmlAttachment(filename: "legacy-msg", contentType: "message/rfc2822"))

        #expect(!NestedEmlViewerEngine.isNestedEmlAttachment(filename: "archive.mbox", contentType: "application/mbox"))
        #expect(!NestedEmlViewerEngine.isNestedEmlAttachment(filename: "invoice.pdf", contentType: "application/pdf"))
        #expect(!NestedEmlViewerEngine.isNestedEmlAttachment(filename: "notes.txt", contentType: "text/plain"))
    }

    @Test func parsesRfc5322WithFoldedHeadersRfc2047SubjectBlockedTrackersAndNestedAttachments() throws {
        let subjectB64 = Data("法务合规证据归档 #42".utf8).base64EncodedString()
        let attachmentB64 = Data("col1,col2\n1,2\n".utf8).base64EncodedString()
        let raw = """
        Return-Path: <bounce@acme.example>
        Authentication-Results: mx.plume.local;
         spf=pass smtp.mailfrom=acme.example;
         dkim=pass header.d=acme.example
        Received-SPF: pass (mx.plume.local: domain of acme.example)
        DKIM-Signature: v=1; a=rsa-sha256; d=acme.example; s=s1; b=abc
        ARC-Seal: i=1; a=rsa-sha256; cv=none
        X-Spam-Status: No, score=-1.2
        From: Legal Desk <legal@acme.example>
        Reply-To: Legal Desk <counsel@acme.example>
        To: Counsel <counsel@plume.local>
        Subject: =?UTF-8?B?\(subjectB64)?=
        Date: Thu, 18 Dec 2025 12:00:00 +0000
        Message-ID: <evidence-42@acme.example>
        MIME-Version: 1.0
        Content-Type: multipart/mixed; boundary="BOUNDARY_1"

        --BOUNDARY_1
        Content-Type: text/html; charset="utf-8"

        <html>
          <head><script>alert(1)</script></head>
          <body>
            <p>Please review the attached ledger.</p>
            <img src="https://tracker.evil.example/px.gif" width="1" height="1" />
          </body>
        </html>

        --BOUNDARY_1
        Content-Type: text/csv; name="../../evil.csv"
        Content-Disposition: attachment; filename="../../evil.csv"
        Content-Transfer-Encoding: base64

        \(attachmentB64)

        --BOUNDARY_1--
        """

        let inspection = try NestedEmlViewerEngine.inspect(
            data: Data(raw.utf8),
            fileName: "evidence.eml",
            depth: 0,
            localeCode: "en"
        )

        #expect(inspection.fileName == "evidence.eml")
        #expect(inspection.depth == 0)
        #expect(inspection.maxDepth == NestedEmlViewerEngine.maxNestingDepth)
        #expect(!inspection.isTruncated)
        #expect(inspection.message.subject == "法务合规证据归档 #42")
        #expect(inspection.message.sanitizedPreviewText.contains("Please review the attached ledger."))
        #expect(!inspection.message.sanitizedPreviewText.contains("alert(1)"))

        #expect(inspection.security.blockedRemoteImageCount == 1)
        #expect(inspection.security.blockedScriptCount == 1)
        #expect(!inspection.security.replyToMismatch)
        #expect(inspection.security.replyToAddress == "counsel@acme.example")
        #expect(inspection.security.authResultsSnippet?.contains("spf=pass smtp.mailfrom=acme.example") == true)
        #expect(inspection.security.hasRiskSignals)

        let secNames = Set(inspection.headers.filter(\.isSecurityRelevant).map { $0.name.lowercased() })
        #expect(secNames.contains("authentication-results"))
        #expect(secNames.contains("received-spf"))
        #expect(secNames.contains("dkim-signature"))
        #expect(secNames.contains("arc-seal"))
        #expect(secNames.contains("return-path"))
        #expect(secNames.contains("reply-to"))
        #expect(secNames.contains("x-spam-status"))
        #expect(!secNames.contains("subject"))

        #expect(inspection.message.attachments.count == 1)
        #expect(inspection.message.attachments.first?.safeFilename == "evil.csv")
    }

    @Test func detectsReplyToMismatchPunycodeHintsAndCleanBaseline() throws {
        let suspiciousRaw = """
        From: CEO Office <ceo@acme-corp.example>
        Reply-To: Urgent Wire <wire@payout.xn--pple-43d.example>
        To: Finance <finance@plume.local>
        Subject: Urgent Wire Transfer
        Content-Type: text/plain; charset="utf-8"

        Please wire funds via https://xn--login-check-99a.example/portal today.
        """
        let suspicious = try NestedEmlViewerEngine.inspect(
            data: Data(suspiciousRaw.utf8),
            fileName: "suspicious.eml"
        )
        #expect(suspicious.security.replyToMismatch)
        #expect(suspicious.security.replyToAddress == "wire@payout.xn--pple-43d.example")
        #expect(suspicious.security.suspiciousHostHints.contains("payout.xn--pple-43d.example"))
        #expect(suspicious.security.suspiciousHostHints.contains("xn--login-check-99a.example"))
        #expect(suspicious.security.hasRiskSignals)

        let cleanRaw = """
        From: Support <support@acme-corp.example>
        Reply-To: Helpdesk <helpdesk@acme-corp.example>
        To: Customer <user@plume.local>
        Subject: Ticket Resolved
        Authentication-Results: mx.plume.local; spf=pass; dkim=pass
        Content-Type: text/plain; charset="utf-8"

        Your support ticket #104 has been closed cleanly.
        """
        let clean = try NestedEmlViewerEngine.inspect(
            data: Data(cleanRaw.utf8),
            fileName: "clean.eml"
        )
        #expect(!clean.security.replyToMismatch)
        #expect(clean.security.blockedRemoteImageCount == 0)
        #expect(clean.security.blockedScriptCount == 0)
        #expect(clean.security.suspiciousHostHints.isEmpty)
        #expect(!clean.security.hasRiskSignals)
    }

    @Test func enforcesEmptyDataParseFailedAndMaxDepthRecursionGuards() throws {
        #expect(throws: NestedEmlError.emptyData) {
            try NestedEmlViewerEngine.inspect(data: Data(), fileName: "empty.eml")
        }

        #expect(throws: NestedEmlError.parseFailed) {
            try NestedEmlViewerEngine.inspect(data: Data([0x00, 0xFF, 0x01, 0x02]), fileName: "corrupt.eml")
        }

        let leafEml = Data("From: a@example.com\nSubject: Leaf\n\nHello".utf8)
        #expect(throws: NestedEmlError.maxDepthExceeded) {
            try NestedEmlViewerEngine.inspect(
                data: leafEml,
                fileName: "too-deep.eml",
                depth: NestedEmlViewerEngine.maxNestingDepth + 1
            )
        }

        let nestedAttachment = LocalArchiveAttachment(
            id: "att-0",
            filename: "inner.eml",
            safeFilename: "inner.eml",
            contentType: "message/rfc822",
            sizeBytes: leafEml.count,
            data: leafEml
        )
        let depth3 = try NestedEmlViewerEngine.inspectNestedAttachment(
            nestedAttachment,
            parentDepth: NestedEmlViewerEngine.maxNestingDepth - 1
        )
        #expect(depth3.depth == NestedEmlViewerEngine.maxNestingDepth)

        #expect(throws: NestedEmlError.maxDepthExceeded) {
            try NestedEmlViewerEngine.inspectNestedAttachment(
                nestedAttachment,
                parentDepth: NestedEmlViewerEngine.maxNestingDepth
            )
        }
    }

    @Test func demoEmlRoundTripsAndBuildsLocalizedMarkdownSummary() throws {
        let demoData = NestedEmlViewerEngine.makeDemoEml()
        let inspection = try NestedEmlViewerEngine.inspect(
            data: demoData,
            fileName: "demo-forwarded.eml",
            depth: 0,
            localeCode: "zh-Hans",
            isDemoSample: true
        )

        #expect(inspection.isDemoSample)
        #expect(inspection.security.replyToMismatch)
        #expect(inspection.security.blockedRemoteImageCount >= 1)
        #expect(inspection.security.authResultsSnippet != nil)
        #expect(inspection.message.attachments.contains(where: { $0.safeFilename == "reconciliation-q4.csv" }))

        guard let nestedEmlAtt = inspection.message.attachments.first(where: {
            NestedEmlViewerEngine.isNestedEmlAttachment(filename: $0.safeFilename, contentType: $0.contentType)
        }) else {
            Issue.record("Expected demo .eml to include a drillable nested .eml attachment")
            return
        }
        let inner = try NestedEmlViewerEngine.inspectNestedAttachment(nestedEmlAtt, parentDepth: inspection.depth)
        #expect(inner.depth == 1)
        #expect(inner.message.subject.contains("Prior Approval"))

        let enMd = NestedEmlViewerEngine.buildMarkdownSummary(inspection, localeCode: "en")
        #expect(enMd.contains("demo-forwarded.eml"))
        #expect(enMd.contains("Security & Privacy"))
        #expect(enMd.contains("reconciliation-q4.csv"))

        let zhMd = NestedEmlViewerEngine.buildMarkdownSummary(inspection, localeCode: "zh-Hans")
        #expect(zhMd.contains("安全与隐私"))
        #expect(zhMd.contains("内嵌附件"))
        #expect(zhMd.contains("安全正文预览"))
    }

    @Test func localizationTablesHaveExactKeyAndPlaceholderParity() {
        let enKeys = Set(NestedEmlViewerL10n.enTable.keys)
        let zhKeys = Set(NestedEmlViewerL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)

        for key in enKeys {
            let enValue = NestedEmlViewerL10n.enTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let zhValue = NestedEmlViewerL10n.zhHansTable[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            #expect(!enValue.isEmpty, "Empty EN value for key: \(key)")
            #expect(!zhValue.isEmpty, "Empty ZH value for key: \(key)")
            #expect(
                extractFormatSpecifiers(from: enValue) == extractFormatSpecifiers(from: zhValue),
                "Format placeholder mismatch for key: \(key)"
            )
        }
    }

    private func extractFormatSpecifiers(from template: String) -> [String] {
        let pattern = /%(?:(?:\d+\$)?(?:lld|\.\d+f|@))/
        return template.matches(of: pattern).map { String($0.output) }
    }
}
