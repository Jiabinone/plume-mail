import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

@Suite("Knowledge Vault Export Studio Tests")
struct KnowledgeVaultTests {
    private func fixedCalendar() -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        return cal
    }

    private func makeDetail(
        id: String,
        threadId: String,
        subject: String,
        fromName: String? = "Alice Chen",
        fromAddress: String = "alice@example.com",
        dateTs: Int64 = 1_766_822_400, // 2025-12-27T08:00:00Z
        textBody: String = "Hello from Plume Mail.",
        sanitizedHtml: String? = nil,
        htmlBody: String? = nil,
        isRead: Bool = false,
        isStarred: Bool = false,
        category: MailCategory = .primary,
        labels: [MailLabel] = [],
        attachments: [AttachmentMeta] = []
    ) -> MessageDetail {
        let summary = MessageSummary(
            id: id,
            accountId: "acc-work",
            folderPath: "INBOX",
            uid: 1,
            threadId: threadId,
            subject: subject,
            from: EmailAddress(name: fromName, address: fromAddress),
            to: [EmailAddress(name: "Jiabin", address: "jiabin@example.com")],
            dateTs: dateTs,
            snippet: String(textBody.prefix(80)),
            isRead: isRead,
            isStarred: isStarred,
            isDraft: false,
            hasAttachments: !attachments.isEmpty,
            needsReply: false,
            category: category,
            labels: labels
        )
        return MessageDetail(
            summary: summary,
            cc: [EmailAddress(name: "Legal Team", address: "legal@example.com")],
            textBody: textBody,
            htmlBody: htmlBody,
            sanitizedHtml: sanitizedHtml,
            attachments: attachments
        )
    }

    @Test("EN and ZH-Hans L10n tables have 100% key and placeholder parity")
    func l10nEnAndZhParity() throws {
        let enKeys = Set(KnowledgeVaultL10n.enTable.keys)
        let zhKeys = Set(KnowledgeVaultL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)

        let placeholderRegex = try NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|@|d|f|s)")
        for key in enKeys {
            let enVal = KnowledgeVaultL10n.enTable[key]!
            let zhVal = KnowledgeVaultL10n.zhHansTable[key]!
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            let enMatches = placeholderRegex.matches(
                in: enVal,
                range: NSRange(enVal.startIndex..., in: enVal)
            ).map { String(enVal[Range($0.range, in: enVal)!]) }.sorted()
            let zhMatches = placeholderRegex.matches(
                in: zhVal,
                range: NSRange(zhVal.startIndex..., in: zhVal)
            ).map { String(zhVal[Range($0.range, in: zhVal)!]) }.sorted()
            #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
        }

        #expect(KnowledgeVaultL10n.resolvedLocaleCode(from: "zh-CN") == "zh-Hans")
        #expect(KnowledgeVaultL10n.resolvedLocaleCode(from: "en_US") == "en")
        #expect(KnowledgeVaultL10n.string("vault.sheet.title", localeCode: "zh-Hans") == "邮件知识库导出工坊")
    }

    @Test("Per-thread grouping merges chronological timeline while per-message splits notes")
    func groupingModesAndScopes() {
        let cal = fixedCalendar()
        let d1 = makeDetail(
            id: "msg-1",
            threadId: "thr-alpha",
            subject: "Q1 Architecture",
            fromName: "Alice Chen",
            dateTs: 1_766_822_400,
            textBody: "First message in thread.",
            isRead: true,
            isStarred: false
        )
        let d2 = makeDetail(
            id: "msg-2",
            threadId: "thr-alpha",
            subject: "Re: Q1 Architecture",
            fromName: "Bob Lin",
            fromAddress: "bob@example.com",
            dateTs: 1_766_826_000,
            textBody: "Second reply in thread.",
            isRead: false,
            isStarred: true
        )
        let d3 = makeDetail(
            id: "msg-3",
            threadId: "thr-beta",
            subject: "Design Review",
            fromName: "Clara Wu",
            fromAddress: "clara@example.com",
            dateTs: 1_766_829_600,
            textBody: "Independent design thread.",
            isRead: false,
            isStarred: false
        )

        let threadPlan = KnowledgeVaultEngine.compile(
            details: [d2, d1, d3],
            options: KnowledgeVaultOptions(groupingMode: .perThread),
            localeCode: "en",
            calendar: cal
        )
        #expect(threadPlan.notes.count == 2)
        #expect(threadPlan.totalMessages == 3)
        // Newest thread first
        #expect(threadPlan.notes[0].threadId == "thr-beta")
        #expect(threadPlan.notes[1].threadId == "thr-alpha")
        #expect(threadPlan.notes[1].messageIds == ["msg-1", "msg-2"])
        #expect(threadPlan.notes[1].markdownContent.contains("## 1. Q1 Architecture"))
        #expect(threadPlan.notes[1].markdownContent.contains("## 2. Re: Q1 Architecture"))

        let messagePlan = KnowledgeVaultEngine.compile(
            details: [d1, d2, d3],
            options: KnowledgeVaultOptions(groupingMode: .perMessage),
            localeCode: "en",
            calendar: cal
        )
        #expect(messagePlan.notes.count == 3)
        #expect(messagePlan.notes.map(\.messageIds) == [["msg-3"], ["msg-2"], ["msg-1"]])

        let unreadPlan = KnowledgeVaultEngine.compile(
            details: [d1, d2, d3],
            options: KnowledgeVaultOptions(scope: .unreadOnly, groupingMode: .perMessage),
            localeCode: "en",
            calendar: cal
        )
        #expect(unreadPlan.notes.count == 2)
        #expect(unreadPlan.notes.flatMap(\.messageIds) == ["msg-3", "msg-2"])

        let starredPlan = KnowledgeVaultEngine.compile(
            details: [d1, d2, d3],
            options: KnowledgeVaultOptions(scope: .starredOnly, groupingMode: .perMessage),
            localeCode: "en",
            calendar: cal
        )
        #expect(starredPlan.notes.count == 1)
        #expect(starredPlan.notes[0].messageIds == ["msg-2"])
    }

    @Test("YAML frontmatter safely escapes quotes, colons, hashes, newlines, and preserves CJK")
    func yamlFrontmatterEscaping() {
        let cal = fixedCalendar()
        let trickySubject = "评审 #1: \"Obsidian\" 配置 \\ 路径\n下一行"
        let d = makeDetail(
            id: "msg-yaml",
            threadId: "thr-yaml",
            subject: trickySubject,
            labels: [MailLabel(id: "l1", name: "Knowledge Base", color: "indigo")]
        )

        let plan = KnowledgeVaultEngine.compile(
            details: [d],
            options: KnowledgeVaultOptions(includeFrontmatter: true),
            localeCode: "zh-Hans",
            calendar: cal
        )
        let md = plan.notes[0].markdownContent
        let expectedTitleLine = "title: \"评审 #1: \\\"Obsidian\\\" 配置 \\\\ 路径\\n下一行\""
        #expect(md.contains("---\n"))
        #expect(md.contains(expectedTitleLine))
        #expect(md.contains("thread_id: \"thr-yaml\""))
        #expect(md.contains("message_count: 1"))
        #expect(md.contains("deep_link: \"plume://message/msg-yaml?account=acc-work\""))
        #expect(md.contains("  - \"knowledge-base\""))

        let noFrontmatterPlan = KnowledgeVaultEngine.compile(
            details: [d],
            options: KnowledgeVaultOptions(includeFrontmatter: false),
            localeCode: "en",
            calendar: cal
        )
        #expect(!noFrontmatterPlan.notes[0].markdownContent.hasPrefix("---\n"))
    }

    @Test("Filename generator blocks traversal, handles long Unicode, and avoids collisions")
    func safeFilenameGenerationAndPattern() {
        let cal = fixedCalendar()
        let dateTs: Int64 = 1_766_822_400 // 2025-12-27

        let f1 = KnowledgeVaultEngine.safeNoteFilename(
            title: "../../etc/passwd: secret*file? <test>",
            dateTs: dateTs,
            stableSeed: "thread:1",
            pattern: .dateAndSubject,
            calendar: cal
        )
        #expect(!f1.contains(".."))
        #expect(!f1.contains("/"))
        #expect(!f1.contains("\\"))
        #expect(!f1.contains(":"))
        #expect(f1.hasPrefix("2025-12-27-"))
        #expect(f1.hasSuffix(".md"))

        let f2 = KnowledgeVaultEngine.safeNoteFilename(
            title: String(repeating: "知识库归档🚀", count: 20),
            dateTs: dateTs,
            stableSeed: "thread:2",
            pattern: .subjectFirst,
            calendar: cal
        )
        #expect(!f2.hasPrefix("2025-12-27-"))
        #expect(f2.contains("-2025-12-27-"))
        #expect(f2.hasSuffix(".md"))

        // Same subject + different thread seeds produce distinct hashes; identical seeds get deduplicated in plan.
        let dA = makeDetail(id: "m-a", threadId: "thr-a", subject: "Weekly Sync")
        let dB = makeDetail(id: "m-b", threadId: "thr-b", subject: "Weekly Sync")
        let plan = KnowledgeVaultEngine.compile(
            details: [dA, dB],
            options: KnowledgeVaultOptions(groupingMode: .perThread),
            calendar: cal
        )
        #expect(plan.notes.count == 2)
        #expect(plan.notes[0].relativePath != plan.notes[1].relativePath)
    }

    @Test("Strips English and Chinese quoted replies while preserving primary message")
    func quotedReplyStripping() {
        let enBody = """
        Approved—let's ship v1 on Friday.

        On Sun, Dec 27, 2025 at 09:00 AM Alice <alice@example.com> wrote:
        > Should we ship v1 this week?
        > Let me know.
        """
        let enStripped = KnowledgeVaultEngine.stripQuotedReplies(from: enBody)
        #expect(enStripped == "Approved—let's ship v1 on Friday.")

        let zhBody = """
        收到，我已更新最终版本。

        在 2025年12月27日 09:00，Alice <alice@example.com> 写道：
        > 请帮忙确认本周是否发布？
        """
        let zhStripped = KnowledgeVaultEngine.stripQuotedReplies(from: zhBody)
        #expect(zhStripped == "收到，我已更新最终版本。")

        let origMarker = """
        Top reply line.

        -----Original Message-----
        From: Bob <bob@example.com>
        Sent: Sunday, December 27, 2025
        """
        #expect(KnowledgeVaultEngine.stripQuotedReplies(from: origMarker) == "Top reply line.")
    }

    @Test("Converts sanitized HTML fallback to clean Markdown and blocks script/javascript links")
    func htmlToMarkdownFallback() {
        let html = """
        <h2>Release Notes</h2>
        <p>Check the <strong>Obsidian</strong> <a href="https://obsidian.md">docs</a> &amp; <a href="javascript:alert(1)">bad</a>.</p>
        <ul><li>Fast &lt;local&gt; export</li><li>Zero dependencies</li></ul>
        <script>window.stealCookies()</script>
        """
        let detail = makeDetail(
            id: "msg-html",
            threadId: "thr-html",
            subject: "HTML Only",
            textBody: "   ",
            sanitizedHtml: html
        )

        let plan = KnowledgeVaultEngine.compile(details: [detail], localeCode: "en")
        let md = plan.notes[0].markdownContent
        #expect(md.contains("## Release Notes"))
        #expect(md.contains("**Obsidian**"))
        #expect(md.contains("[docs](https://obsidian.md)"))
        #expect(!md.contains("javascript:"))
        #expect(!md.contains("stealCookies"))
        #expect(md.contains("- Fast <local> export"))
    }

    @Test("Generates Obsidian [[wikilinks]], attachments table, deep links, and index.md MOC")
    func wikilinksAttachmentsAndIndexMoc() {
        let d = makeDetail(
            id: "msg-moc",
            threadId: "thr-moc",
            subject: "Board Pack",
            fromName: "Alice [PM] | Core",
            fromAddress: "alice@example.com",
            attachments: [
                AttachmentMeta(
                    partId: "p1",
                    filename: "Q1|Plan.pdf",
                    contentType: "application/pdf",
                    sizeBytes: 1024,
                    contentId: nil,
                    isInline: false
                )
            ]
        )

        let wikiPlan = KnowledgeVaultEngine.compile(
            details: [d],
            options: KnowledgeVaultOptions(
                linkStyle: .obsidianWikilink,
                includeAttachmentsTable: true,
                includeDeepLink: true,
                generateIndexMOC: true
            ),
            localeCode: "en",
            calendar: fixedCalendar()
        )

        let noteMd = wikiPlan.notes[0].markdownContent
        #expect(noteMd.contains("[[Alice (PM) - Core]]"))
        #expect(noteMd.contains("Q1\\|Plan.pdf"))
        #expect(noteMd.contains("plume://message/msg-moc?account=acc-work"))

        let moc = wikiPlan.indexNote
        #expect(moc != nil)
        #expect(moc?.relativePath == "index.md")
        #expect(moc?.markdownContent.contains("type: \"moc\"") == true)
        #expect(moc?.markdownContent.contains("[[notes/") == true)
        #expect(moc?.markdownContent.contains("[[Alice (PM) - Core]] — 1 note(s)") == true)

        let plainPlan = KnowledgeVaultEngine.compile(
            details: [d],
            options: KnowledgeVaultOptions(linkStyle: .plainText, generateIndexMOC: false)
        )
        #expect(plainPlan.indexNote == nil)
        #expect(!plainPlan.notes[0].markdownContent.contains("[["))
    }

    @Test("Redacts secrets and phone numbers when redactSensitiveData is enabled")
    func redactionIntegration() {
        let d = makeDetail(
            id: "msg-pii",
            threadId: "thr-pii",
            subject: "Key sk-proj-AbCdEfGhIjKlMnOpQrSt1234",
            textBody: "Token: sk-proj-AbCdEfGhIjKlMnOpQrSt1234\nPhone: 13800138000"
        )

        let unredacted = KnowledgeVaultEngine.compile(
            details: [d],
            options: KnowledgeVaultOptions(redactSensitiveData: false)
        )
        #expect(unredacted.notes[0].markdownContent.contains("sk-proj-AbCdEfGhIjKlMnOpQrSt1234"))
        #expect(unredacted.notes[0].markdownContent.contains("13800138000"))

        let redacted = KnowledgeVaultEngine.compile(
            details: [d],
            options: KnowledgeVaultOptions(redactSensitiveData: true)
        )
        let md = redacted.notes[0].markdownContent
        #expect(!md.contains("sk-proj-AbCdEfGhIjKlMnOpQrSt1234"))
        #expect(!md.contains("13800138000"))
        #expect(md.contains("[REDACTED:SECRET]"))
        #expect(md.contains("[REDACTED:PHONE]"))
    }

    @Test("writeVault writes UTF-8 files to disk and rejects path traversal")
    func writeVaultToDiskAndRejectTraversal() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("plume-vault-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let demoPlan = KnowledgeVaultEngine.compile(
            details: KnowledgeVaultEngine.demoDetails(localeCode: "zh-Hans"),
            localeCode: "zh-Hans"
        )
        let result = try KnowledgeVaultEngine.writeVault(plan: demoPlan, to: tempRoot)
        #expect(result.filesWritten == demoPlan.allFiles.count)
        #expect(result.totalBytes > 0)
        #expect(result.indexFileURL != nil)

        for file in demoPlan.allFiles {
            let writtenURL = tempRoot.appendingPathComponent(file.relativePath)
            let readBack = try String(contentsOf: writtenURL, encoding: .utf8)
            #expect(readBack == file.markdownContent)
        }

        // Verify path-traversal rejection
        for maliciousPath in ["../escape.md", "/tmp/abs.md", "notes/../../escape.md", "notes\\win.md", ""] {
            let maliciousNote = KnowledgeVaultNote(
                relativePath: maliciousPath,
                title: "Bad",
                threadId: "t",
                messageIds: ["m"],
                senders: [],
                labels: [],
                dateStartTs: 0,
                dateEndTs: 0,
                markdownContent: "# Bad"
            )
            let badPlan = KnowledgeVaultPlan(
                notes: [maliciousNote],
                indexNote: nil,
                totalMessages: 1,
                totalBytes: 5,
                warnings: []
            )
            #expect(throws: KnowledgeVaultError.unsafeRelativePath(maliciousPath)) {
                _ = try KnowledgeVaultEngine.writeVault(plan: badPlan, to: tempRoot)
            }
        }
    }

    @Test("Localized unknown sender and redaction of sender/recipient names and attachment filenames")
    func localizedUnknownSenderAndExtendedRedaction() {
        let emptySender = EmailAddress(name: "", address: "")
        #expect(KnowledgeVaultEngine.formatSender(emptySender, style: .plainText, localeCode: "en") == "Unknown Sender")
        #expect(KnowledgeVaultEngine.formatSender(emptySender, style: .plainText, localeCode: "zh-Hans") == "未知发件人")

        let base = makeDetail(
            id: "msg-ext-pii",
            threadId: "thr-ext-pii",
            subject: "Quarterly report",
            textBody: "See attached report."
        )
        let summary = MessageSummary(
            id: base.summary.id,
            accountId: base.summary.accountId,
            folderPath: base.summary.folderPath,
            uid: base.summary.uid,
            threadId: base.summary.threadId,
            subject: base.summary.subject,
            from: EmailAddress(name: "Alice 13800138000", address: "alice@example.com"),
            to: [EmailAddress(name: "Bob sk-proj-AbCdEfGhIjKlMnOpQrSt1234", address: "bob@example.com")],
            dateTs: base.summary.dateTs,
            snippet: base.summary.snippet,
            isRead: base.summary.isRead,
            isStarred: base.summary.isStarred,
            isDraft: base.summary.isDraft,
            hasAttachments: true,
            needsReply: base.summary.needsReply,
            category: base.summary.category,
            labels: base.summary.labels
        )
        let detail = MessageDetail(
            summary: summary,
            cc: [EmailAddress(name: "Carol 13900139000", address: "carol@example.com")],
            textBody: base.textBody,
            htmlBody: nil,
            sanitizedHtml: nil,
            attachments: [
                AttachmentMeta(
                    partId: "1",
                    filename: "backup-sk-proj-AbCdEfGhIjKlMnOpQrSt1234-13800138000.txt",
                    contentType: "text/plain",
                    sizeBytes: 128,
                    isInline: false
                )
            ]
        )

        let redacted = KnowledgeVaultEngine.compile(
            details: [detail],
            options: KnowledgeVaultOptions(redactSensitiveData: true)
        )
        let md = redacted.notes[0].markdownContent
        #expect(!md.contains("13800138000"))
        #expect(!md.contains("13900139000"))
        #expect(!md.contains("sk-proj-AbCdEfGhIjKlMnOpQrSt1234"))
        #expect(md.contains("[[Alice (REDACTED:PHONE)]]"))
        #expect(md.contains("[[Bob (REDACTED:SECRET)]]"))
        #expect(md.contains("[[Carol (REDACTED:PHONE)]]"))
        #expect(md.contains("[REDACTED:SECRET]"))
    }
}
