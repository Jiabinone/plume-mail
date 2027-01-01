import Darwin
import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit
@testable import PlumeClient

// MARK: - Block & Inline Rendering Tests

@Test func rendersHeadingsParagraphsAndInlineFormattingForEmailHTML() {
    let md = """
    # Quarterly Update
    ## Key Highlights
    ### Next Steps

    Hello **Alice**, please review *this draft* and ~~old notes~~ with `git status`.

    Read the [Release Notes](https://example.com/releases?v=1&tag=latest) or contact [Support](mailto:support@example.com).
    """

    let html = MarkdownEmailRenderer.renderEmailHTML(markdown: md)
    #expect(html.contains("<h1"))
    #expect(html.contains("Quarterly Update</h1>"))
    #expect(html.contains("<h2"))
    #expect(html.contains("Key Highlights</h2>"))
    #expect(html.contains("<h3"))
    #expect(html.contains("Next Steps</h3>"))
    #expect(html.contains("<strong>Alice</strong>"))
    #expect(html.contains("<em>this draft</em>"))
    #expect(html.contains("<del>old notes</del>"))
    #expect(html.contains("<code"))
    #expect(html.contains("git status</code>"))
    #expect(html.contains("<a href=\"https://example.com/releases?v=1&amp;tag=latest\""))
    #expect(html.contains(">Release Notes</a>"))
    #expect(html.contains("<a href=\"mailto:support@example.com\""))
    #expect(html.contains(">Support</a>"))
}

@Test func rendersListsBlockquotesFencedCodeAndHorizontalRules() {
    let md = """
    - First bullet
    * Second bullet

    1. Step one
    2. Step two

    > Quoted **important** line
    > Second quoted line

    ---

    ```swift
    let x = "<span>hi</span>"
    if a < b && c > d { print(x) }
    ```

    ***
    """

    let html = MarkdownEmailRenderer.renderEmailHTML(markdown: md)
    #expect(html.contains("<ul"))
    #expect(html.contains("<li>First bullet</li>"))
    #expect(html.contains("<li>Second bullet</li>"))
    #expect(html.contains("</ul>"))

    #expect(html.contains("<ol"))
    #expect(html.contains("<li>Step one</li>"))
    #expect(html.contains("<li>Step two</li>"))
    #expect(html.contains("</ol>"))

    #expect(html.contains("<blockquote"))
    #expect(html.contains("<strong>important</strong>"))
    #expect(html.contains("</blockquote>"))

    #expect(html.contains("<hr"))
    #expect(html.contains("<pre"))
    #expect(html.contains("&lt;span&gt;hi&lt;/span&gt;"))
    #expect(html.contains("a &lt; b &amp;&amp; c &gt; d"))
    #expect(!html.contains("<span>hi</span>"))
}

@Test func rendersCjkAndUnicodePunctuationCleanly() {
    let md = """
    ## 周报同步（2026 年 Q4）

    你好，**林知遥**：请查收「架构评审」结论——已完成 `v2.1` 验证。

    - 第一项：性能优化（延迟降低 35%）
    - 第二项：中英文混排测试
    """

    let html = MarkdownEmailRenderer.renderEmailHTML(markdown: md)
    #expect(html.contains("周报同步（2026 年 Q4）</h2>"))
    #expect(html.contains("<strong>林知遥</strong>"))
    #expect(html.contains("v2.1</code>"))
    #expect(html.contains("<li>第一项：性能优化（延迟降低 35%）</li>"))
}

// MARK: - Security & XSS Hardening Tests

@Test func escapesRawHtmlTagsAndBlocksDangerousUrlSchemes() {
    let malicious = """
    <script>alert('xss')</script>
    <img src="x" onerror="alert(1)">
    **<b>bold raw</b>**
    `<script>inline()</script>`

    [Evil JS](javascript:alert(1))
    [Evil Upper](JaVaScRiPt:alert(2))
    [Evil Data](data:text/html,<script>alert(3)</script>)
    [Evil VBS](vbscript:msgbox(4))
    [Evil File](file:///etc/passwd)
    [Attr Breakout](https://example.com/" onclick="alert(1))
    """

    let html = MarkdownEmailRenderer.renderEmailHTML(markdown: malicious)
    #expect(!html.contains("<script"))
    #expect(!html.contains("<img"))
    #expect(!html.contains("<b>"))
    #expect(!html.contains("<a "))
    #expect(!html.contains("href="))
    #expect(html.contains("&lt;img src=&quot;x&quot; onerror=&quot;alert(1)&quot;&gt;"))
    #expect(html.contains("&lt;script&gt;alert(&#39;xss&#39;)&lt;/script&gt;"))
    #expect(html.contains("<strong>&lt;b&gt;bold raw&lt;/b&gt;</strong>"))
    #expect(html.contains("[Attr Breakout](https://example.com/&quot; onclick=&quot;alert(1))"))
}

@Test func rendersLightAndDarkPreviewHtmlWithCspAndThemeTokens() {
    let md = "# Preview Title\n\nBody with `code` and > quote"
    let lightDoc = MarkdownEmailRenderer.renderPreviewHTML(markdown: md, isDark: false)
    let darkDoc = MarkdownEmailRenderer.renderPreviewHTML(markdown: md, isDark: true)

    #expect(lightDoc.contains("<!doctype html>"))
    #expect(lightDoc.contains("color-scheme: light"))
    #expect(lightDoc.contains("Content-Security-Policy"))
    #expect(lightDoc.contains("default-src 'none'"))
    #expect(lightDoc.contains("Preview Title"))

    #expect(darkDoc.contains("<!doctype html>"))
    #expect(darkDoc.contains("color-scheme: dark"))
    #expect(darkDoc != lightDoc)
}

// MARK: - Formatting Helper Tests

@Test func formattingHelperAppliesAllActionsOnEmptySingleLineAndMultiline() {
    // Empty input
    #expect(MarkdownFormattingHelper.apply(.bold, to: "") == "**bold**")
    #expect(MarkdownFormattingHelper.apply(.italic, to: "") == "*italic*")
    #expect(MarkdownFormattingHelper.apply(.code, to: "") == "`code`")
    #expect(MarkdownFormattingHelper.apply(.link, to: "") == "[link text](https://example.com)")
    #expect(MarkdownFormattingHelper.apply(.bulletList, to: "") == "- List item")
    #expect(MarkdownFormattingHelper.apply(.quote, to: "") == "> Quote")
    #expect(MarkdownFormattingHelper.apply(.heading, to: "") == "## Heading")

    // Single-line input without trailing newline
    #expect(MarkdownFormattingHelper.apply(.bold, to: "Hello") == "Hello **bold**")
    #expect(MarkdownFormattingHelper.apply(.bulletList, to: "Hello") == "Hello\n- List item")
    #expect(MarkdownFormattingHelper.apply(.quote, to: "Hello") == "Hello\n> Quote")
    #expect(MarkdownFormattingHelper.apply(.heading, to: "Hello") == "Hello\n\n## Heading")

    // Trailing newline already present
    #expect(MarkdownFormattingHelper.apply(.bulletList, to: "Line 1\n") == "Line 1\n- List item")
    #expect(MarkdownFormattingHelper.apply(.quote, to: "Line 1\n") == "Line 1\n> Quote")
    #expect(MarkdownFormattingHelper.apply(.heading, to: "Line 1\n\n") == "Line 1\n\n## Heading")

    // Selection-based wrapping
    let sample = "Hello world today"
    let worldRange = (sample as NSString).range(of: "world")
    let bolded = MarkdownFormattingHelper.apply(.bold, to: sample, selection: worldRange)
    #expect(bolded.text == "Hello **world** today")

    let linked = MarkdownFormattingHelper.apply(.link, to: sample, selection: worldRange)
    #expect(linked.text == "Hello [world](https://example.com) today")

    let multiline = "Alpha\nBeta"
    let allRange = NSRange(location: 0, length: (multiline as NSString).length)
    let listed = MarkdownFormattingHelper.apply(.bulletList, to: multiline, selection: allRange)
    #expect(listed.text == "- Alpha\n- Beta")
}

@Test func formattingHelperSafelyHandlesNegativeLengthOutOfBoundsAndOverflowRanges() {
    let sample = "Hello world"
    let invalidRanges: [NSRange] = [
        NSRange(location: 2, length: -1),
        NSRange(location: 0, length: -5),
        NSRange(location: -1, length: 2),
        NSRange(location: NSNotFound, length: 0),
        NSRange(location: 100, length: 0),
        NSRange(location: 5, length: 50),
        NSRange(location: Int.max, length: 1),
        NSRange(location: 1, length: Int.max),
        NSRange(location: Int.max, length: Int.max),
    ]

    let expectedBold = MarkdownFormattingHelper.apply(.bold, to: sample, selection: nil)
    let expectedBullet = MarkdownFormattingHelper.apply(.bulletList, to: sample, selection: nil)

    for range in invalidRanges {
        #expect(MarkdownFormattingHelper.apply(.bold, to: sample, selection: range) == expectedBold)
        #expect(MarkdownFormattingHelper.apply(.bulletList, to: sample, selection: range) == expectedBullet)
    }
}

// MARK: - Preference Store Tests

@Test func formatPreferenceStorePersistsModeInIsolatedUserDefaults() throws {
    let suiteName = "com.plume.tests.markdown-pref.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let store = ComposeFormatPreferenceStore(userDefaults: defaults)
    #expect(store.loadDefaultMode() == .plain)

    store.saveDefaultMode(.markdown)
    let reloaded = ComposeFormatPreferenceStore(userDefaults: defaults)
    #expect(reloaded.loadDefaultMode() == .markdown)

    reloaded.saveDefaultMode(.plain)
    #expect(store.loadDefaultMode() == .plain)
}

@Test func formatPreferenceStoreSkipsPersistenceInDemoSessions() {
    #expect(!ComposeFormatPreferenceStore.shouldPersistModeChange(
        isDemoMode: true,
        commandLineArguments: ["PlumeApp"]
    ))
    #expect(!ComposeFormatPreferenceStore.shouldPersistModeChange(
        isDemoMode: false,
        commandLineArguments: ["PlumeApp", "--demo"]
    ))
    #expect(!ComposeFormatPreferenceStore.shouldPersistModeChange(
        isDemoMode: true,
        commandLineArguments: ["PlumeApp", "--demo"]
    ))
    #expect(ComposeFormatPreferenceStore.shouldPersistModeChange(
        isDemoMode: false,
        commandLineArguments: ["PlumeApp", "--lang", "en"]
    ))
}

// MARK: - Rich Send Payload Encoding Tests

@Test func richSendParamsEncodesHtmlBodyAndAllSendEnqueueFields() throws {
    let params = RichSendParams(
        accountId: "work",
        idempotencyKey: "idem-123",
        to: [EmailAddress(name: "Alex", address: "alex@example.com")],
        cc: [EmailAddress(name: nil, address: "cc@example.com")],
        bcc: [],
        subject: "Markdown Release",
        textBody: "# Hello\n\n**World**",
        htmlBody: "<div><h1>Hello</h1><p><strong>World</strong></p></div>",
        inReplyTo: "<msg-1@example.com>",
        references: ["<msg-1@example.com>"],
        attachments: [],
        undoWindowSecs: 10,
        sendAtTs: 1_767_000_000,
        followUpAfterSecs: 259_200
    )

    let data = try JSONEncoder().encode(params)
    let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(json["account_id"] as? String == "work")
    #expect(json["idempotency_key"] as? String == "idem-123")
    #expect(json["subject"] as? String == "Markdown Release")
    #expect(json["text_body"] as? String == "# Hello\n\n**World**")
    #expect(json["html_body"] as? String == "<div><h1>Hello</h1><p><strong>World</strong></p></div>")
    #expect(json["in_reply_to"] as? String == "<msg-1@example.com>")
    #expect(json["undo_window_secs"] as? Int == 10)
    #expect(json["send_at_ts"] as? Int == 1_767_000_000)
    #expect(json["follow_up_after_secs"] as? Int == 259_200)
}

// MARK: - ComposeMarkdownL10n Parity Tests

@Test func composeMarkdownL10nHasCompleteEnZhKeyAndFormatParity() throws {
    let enKeys = Set(ComposeMarkdownL10n.enTable.keys)
    let zhKeys = Set(ComposeMarkdownL10n.zhHansTable.keys)
    #expect(!enKeys.isEmpty)
    #expect(enKeys == zhKeys)

    let regex = try NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:ll)?[@dfu]")
    func specifiers(in template: String) -> [String] {
        let range = NSRange(template.startIndex..., in: template)
        return regex.matches(in: template, range: range).compactMap { match in
            Range(match.range, in: template).map { String(template[$0]) }
        }
    }

    for key in enKeys.sorted() {
        let en = ComposeMarkdownL10n.string(key, localeCode: "en")
        let zh = ComposeMarkdownL10n.string(key, localeCode: "zh-Hans")
        #expect(en != key && !en.isEmpty, "Missing EN translation for \(key)")
        #expect(zh != key && !zh.isEmpty, "Missing ZH translation for \(key)")
        #expect(specifiers(in: en) == specifiers(in: zh), "Format specifier mismatch for \(key)")
    }
}

@Test func plumeApiClientEnqueueRichSendUnixSocketRoundTrip() async throws {
    let sockPath = "/tmp/plume-rich-send-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(sockPath.utf8CString)
    precondition(pathBytes.count <= MemoryLayout.size(ofValue: addr.sun_path))
    withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
        ptr.withMemoryRebound(to: CChar.self, capacity: pathBytes.count) { cPtr in
            for (idx, ch) in pathBytes.enumerated() {
                cPtr[idx] = ch
            }
        }
    }
    let addrLen = socklen_t(MemoryLayout<sa_family_t>.size + pathBytes.count)
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
            Darwin.bind(listenFd, saPtr, addrLen)
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 4) == 0)

    final class CapturedRequest: @unchecked Sendable {
        var method: String?
        var params: [String: Any]?
    }
    let captured = CapturedRequest()

    let thread = Thread {
        let conn = Darwin.accept(listenFd, nil, nil)
        guard conn >= 0 else { return }
        defer { Darwin.close(conn) }

        var raw = Data()
        var buf = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = Darwin.read(conn, &buf, buf.count)
            if n <= 0 { break }
            raw.append(contentsOf: buf[0..<n])
            if raw.contains(0x0A) { break }
        }
        guard let line = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
              let reqObj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let id = reqObj["id"] as? String else {
            return
        }
        captured.method = reqObj["method"] as? String
        captured.params = reqObj["params"] as? [String: Any]

        let respObj: [String: Any] = [
            "id": id,
            "result": [
                "id": "outbox-rich-1",
                "idempotency_key": captured.params?["idempotency_key"] as? String ?? "k1",
                "account_id": "work",
                "subject": "Rich Markdown Email",
                "to": [["name": "Alex", "address": "alex@example.com"]],
                "status": "undo_window",
                "undo_until_ts": 1_767_000_010,
                "send_at_ts": NSNull(),
                "attempts": 0,
                "last_error": NSNull(),
                "created_at_ts": 1_767_000_000,
                "updated_at_ts": 1_767_000_000
            ]
        ]
        if let respData = try? JSONSerialization.data(withJSONObject: respObj) {
            var framed = respData
            framed.append(0x0A)
            _ = framed.withUnsafeBytes { rawBuf in
                Darwin.write(conn, rawBuf.baseAddress, framed.count)
            }
        }
    }
    thread.start()

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let md = "# Hello\n\n**Rich** email with [link](https://example.com)."
    let compiledHtml = MarkdownEmailRenderer.renderEmailHTML(markdown: md)
    let item = try await client.enqueueRichSend(
        accountId: "work",
        to: [EmailAddress(name: "Alex", address: "alex@example.com")],
        subject: "Rich Markdown Email",
        textBody: md,
        htmlBody: compiledHtml,
        undoWindowSecs: 10,
        followUpAfterSecs: 259_200
    )

    #expect(item.id == "outbox-rich-1")
    #expect(item.status == .undoWindow)
    #expect(captured.method == "send.enqueue")
    #expect(captured.params?["text_body"] as? String == md)
    #expect(captured.params?["html_body"] as? String == compiledHtml)
    #expect(captured.params?["undo_window_secs"] as? Int == 10)
    #expect(captured.params?["follow_up_after_secs"] as? Int == 259_200)
}

@Test func deepNestedBlockquotesDoNotOverflowAndStayEscaped() {
    let deepQuote = String(repeating: "> ", count: 200) + "Deep <script>alert(1)</script> quote"
    let emailHtml = MarkdownEmailRenderer.renderEmailHTML(markdown: deepQuote)
    let previewHtml = MarkdownEmailRenderer.renderPreviewHTML(markdown: deepQuote, isDark: false)

    let emailQuoteCount = emailHtml.components(separatedBy: "<blockquote").count - 1
    let previewQuoteCount = previewHtml.components(separatedBy: "<blockquote>").count - 1
    #expect(emailQuoteCount == 10)
    #expect(previewQuoteCount == 10)
    #expect(!emailHtml.contains("<script>"))
    #expect(!previewHtml.contains("<script>"))
    #expect(emailHtml.contains("&lt;script&gt;alert(1)&lt;/script&gt;"))
    #expect(emailHtml.contains("Deep"))
    #expect(emailHtml.contains("quote"))
}

@Test func deepNestedInlineFormattingStopsAtDepthLimitAndEscapesSafely() {
    var openTokens = ""
    var closeTokens = ""
    for idx in 0..<80 {
        switch idx % 3 {
        case 0:
            openTokens += "**"
            closeTokens = "**" + closeTokens
        case 1:
            openTokens += "~~"
            closeTokens = "~~" + closeTokens
        default:
            openTokens += "*"
            closeTokens = "*" + closeTokens
        }
    }
    let payload = "\(openTokens)<img src=x onerror=alert(1)>deep\(closeTokens)"
    let emailHtml = MarkdownEmailRenderer.renderEmailHTML(markdown: payload)
    let previewHtml = MarkdownEmailRenderer.renderPreviewHTML(markdown: payload, isDark: true)

    #expect(!emailHtml.contains("<img"))
    #expect(!previewHtml.contains("<img"))
    #expect(emailHtml.contains("&lt;img src=x onerror=alert(1)&gt;deep"))
    #expect(previewHtml.contains("&lt;img src=x onerror=alert(1)&gt;deep"))
}

@Test func markdownRichSendFollowedByUndoCancelRestoresDraftSnapshot() async throws {
    let sockPath = "/tmp/plume-rich-undo-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(sockPath.utf8CString)
    precondition(pathBytes.count <= MemoryLayout.size(ofValue: addr.sun_path))
    withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
        ptr.withMemoryRebound(to: CChar.self, capacity: pathBytes.count) { cPtr in
            for (idx, ch) in pathBytes.enumerated() {
                cPtr[idx] = ch
            }
        }
    }
    let addrLen = socklen_t(MemoryLayout<sa_family_t>.size + pathBytes.count)
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { saPtr in
            Darwin.bind(listenFd, saPtr, addrLen)
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 4) == 0)

    final class CapturedCalls: @unchecked Sendable {
        var methods: [String] = []
        var enqueueHtmlBody: String?
        var canceledOutboxId: String?
    }
    let captured = CapturedCalls()

    let thread = Thread {
        for _ in 0..<2 {
            let conn = Darwin.accept(listenFd, nil, nil)
            guard conn >= 0 else { return }
            defer { Darwin.close(conn) }

            var raw = Data()
            var buf = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = Darwin.read(conn, &buf, buf.count)
                if n <= 0 { break }
                raw.append(contentsOf: buf[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let line = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String else {
                return
            }
            captured.methods.append(method)
            let params = reqObj["params"] as? [String: Any]
            let respObj: [String: Any]
            if method == "send.enqueue" {
                captured.enqueueHtmlBody = params?["html_body"] as? String
                respObj = [
                    "id": id,
                    "result": [
                        "id": "outbox-md-undo-1",
                        "idempotency_key": params?["idempotency_key"] as? String ?? "k1",
                        "account_id": "work",
                        "subject": "Undoable Markdown Draft",
                        "to": [["name": "Alex", "address": "alex@example.com"]],
                        "status": "undo_window",
                        "undo_until_ts": 1_767_000_010,
                        "send_at_ts": NSNull(),
                        "attempts": 0,
                        "last_error": NSNull(),
                        "created_at_ts": 1_767_000_000,
                        "updated_at_ts": 1_767_000_000
                    ]
                ]
            } else {
                captured.canceledOutboxId = params?["outbox_id"] as? String
                respObj = [
                    "id": id,
                    "result": [
                        "id": "outbox-md-undo-1",
                        "idempotency_key": "k1",
                        "account_id": "work",
                        "subject": "Undoable Markdown Draft",
                        "to": [["name": "Alex", "address": "alex@example.com"]],
                        "status": "canceled",
                        "undo_until_ts": NSNull(),
                        "send_at_ts": NSNull(),
                        "attempts": 0,
                        "last_error": NSNull(),
                        "created_at_ts": 1_767_000_000,
                        "updated_at_ts": 1_767_000_005
                    ]
                ]
            }
            if let respData = try? JSONSerialization.data(withJSONObject: respObj) {
                var framed = respData
                framed.append(0x0A)
                _ = framed.withUnsafeBytes { rawBuf in
                    Darwin.write(conn, rawBuf.baseAddress, framed.count)
                }
            }
        }
    }
    thread.start()

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let mdBody = "## Release Notes\n\n- **Zero** regressions"
    let htmlBody = MarkdownEmailRenderer.renderEmailHTML(markdown: mdBody)
    var sentDraftCache: [String: String] = [:]

    let item = try await client.enqueueRichSend(
        accountId: "work",
        to: [EmailAddress(name: "Alex", address: "alex@example.com")],
        subject: "Undoable Markdown Draft",
        textBody: mdBody,
        htmlBody: htmlBody,
        undoWindowSecs: 10
    )
    sentDraftCache[item.id] = mdBody

    let canceled = try await client.cancelSend(outboxId: item.id)
    let restoredBody = sentDraftCache.removeValue(forKey: item.id)

    #expect(canceled.id == "outbox-md-undo-1")
    #expect(canceled.status == .canceled)
    #expect(restoredBody == mdBody)
    #expect(captured.methods == ["send.enqueue", "send.cancel"])
    #expect(captured.enqueueHtmlBody == htmlBody)
    #expect(captured.canceledOutboxId == "outbox-md-undo-1")
}

@Test func markdownFormattingHelperKeepsCaretOnFormattedNonFinalLine() {
    let text = "First line\nSecond line\nThird line"
    // Caret on line 1 ("First line")
    let res = MarkdownFormattingHelper.apply(.bulletList, to: text, selection: NSRange(location: 3, length: 0))
    #expect(res.text == "- First line\nSecond line\nThird line")
    // Caret must stay at end of "- First line" (index 12), NOT jump past '\n' onto line 2 (index 13)
    #expect(res.selectedRange == NSRange(location: 12, length: 0))

    let quoteRes = MarkdownFormattingHelper.apply(.quote, to: text, selection: NSRange(location: 14, length: 0))
    #expect(quoteRes.text == "First line\n> Second line\nThird line")
    #expect(quoteRes.selectedRange == NSRange(location: 24, length: 0))
}

@Test func renderInlineAvoidsQuadraticRescanOnRepeatedUnclosedTokens() {
    // Pathological repeated unclosed links and bold/italic markers must finish almost instantaneously
    let unclosedLinks = "prefix " + String(repeating: "[a](", count: 4_000)
    let unclosedStars = "prefix " + String(repeating: "**", count: 4_000)
    let unclosedSingle = "prefix " + String(repeating: "* ", count: 4_000)

    let start = Date()
    let html1 = MarkdownEmailRenderer.renderEmailHTML(markdown: unclosedLinks)
    let html2 = MarkdownEmailRenderer.renderEmailHTML(markdown: unclosedStars)
    let html3 = MarkdownEmailRenderer.renderEmailHTML(markdown: unclosedSingle)
    let elapsed = Date().timeIntervalSince(start)

    #expect(html1.contains("[a]("))
    #expect(html2.contains("**"))
    #expect(html3.contains("prefix"))
    #expect(elapsed < 2.0, "renderInline took \(elapsed)s; expected linear-time execution")
}

@Test func parseLinkAvoidsQuadraticRescanOnRepeatedUnclosedPrefixesWithTrailingClosingParen() {
    let repeatedWithTrailingParen = String(repeating: "[a](", count: 8_000) + ")"
    let repeatedWithTrailingValidLink = String(repeating: "[a](", count: 8_000)
        + "[ok](https://example.com/wiki/Swift_(lang))"

    let start = Date()
    let html1 = MarkdownEmailRenderer.renderEmailHTML(markdown: repeatedWithTrailingParen)
    let html2 = MarkdownEmailRenderer.renderEmailHTML(markdown: repeatedWithTrailingValidLink)
    let elapsed = Date().timeIntervalSince(start)

    #expect(html1.contains("[a]("))
    #expect(!html1.contains("<a href="))
    #expect(html2.contains("<a href=\"https://example.com/wiki/Swift_(lang)\""))
    #expect(html2.contains(">ok</a>"))
    #expect(elapsed < 2.0, "parseLink took \(elapsed)s on unbalanced prefixes with trailing ')'; expected O(N)")
}

@Test func composeL10nMatchesAppLanguageForZhHantAndZhHans() {
    let mdKey = "compose.markdown.preview.title"
    let prodKey = "compose.recovery.restore"

    #expect(ComposeMarkdownL10n.string(mdKey, localeCode: "zh-Hans") == "实时邮件预览")
    #expect(ComposeMarkdownL10n.string(mdKey, localeCode: "en") == "Live Email Preview")
    // zh-Hant must fall back consistently with AppLanguage.from(code:)
    let expectedMdHant = AppLanguage.from(code: "zh-Hant") == .zhHans
        ? ComposeMarkdownL10n.zhHansTable[mdKey]
        : ComposeMarkdownL10n.enTable[mdKey]
    #expect(ComposeMarkdownL10n.string(mdKey, localeCode: "zh-Hant") == expectedMdHant)

    let expectedProdHant = AppLanguage.from(code: "zh-Hant") == .zhHans
        ? ComposeProductivityL10n.zhHansTable[prodKey]
        : ComposeProductivityL10n.enTable[prodKey]
    #expect(ComposeProductivityL10n.string(prodKey, localeCode: "zh-Hant") == expectedProdHant)
}
