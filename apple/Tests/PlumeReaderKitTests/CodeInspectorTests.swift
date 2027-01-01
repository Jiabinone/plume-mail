import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeReaderKit

@Suite("Reader Code, JSON, Diff & Stack-Trace Inspector")
struct CodeInspectorTests {
    // MARK: - Fenced Markdown & HTML Extraction

    @Test("Extracts fenced code blocks with and without language hints")
    func fencedCodeBlockExtraction() {
        let body = """
        Hi team, please review the query and helper below:

        ```sql
        SELECT id, subject
        FROM messages
        WHERE is_read = 0;
        ```

        ```
        let x = 42
        print(x)
        ```
        """

        let blocks = CodeInspectorEngine.extract(textBody: body, htmlBody: nil)
        #expect(blocks.count == 2)

        #expect(blocks[0].kind == .sql)
        #expect(blocks[0].languageLabel == "SQL")
        #expect(blocks[0].lineCount == 3)
        #expect(blocks[0].rawContent.contains("FROM messages"))

        #expect(blocks[1].kind == .code)
        #expect(blocks[1].languageLabel == "Code")
        #expect(blocks[1].rawContent == "let x = 42\nprint(x)")
    }

    @Test("Decodes HTML pre/code blocks, unescapes entities, and ignores inline code or scripts")
    func htmlPreCodeExtractionAndEntityDecoding() {
        let html = """
        <style>pre { font-family: monospace; }</style>
        <script>const decoy = "<pre><code>ignored()</code></pre>";</script>
        <!-- <pre><code>commentedOut()</code></pre> -->
        <p>Inline token <code>foo_bar</code> should not trigger a block.</p>
        <pre><code class="language-rust">fn check(a: i32, b: i32) -&gt; bool {
            a &lt; b &amp;&amp; &quot;ok&quot;.len() == 2
        }</code></pre>
        """

        let blocks = CodeInspectorEngine.extract(textBody: "", htmlBody: html)
        #expect(blocks.count == 1)
        #expect(blocks[0].kind == .code)
        #expect(blocks[0].languageLabel == "Rust")
        #expect(blocks[0].rawContent.contains("-> bool"))
        #expect(blocks[0].rawContent.contains("a < b && \"ok\".len() == 2"))
    }

    // MARK: - JSON Detection, Pretty-Print & Minify

    @Test("Detects minified JSON, round-trips pretty-print/minify, and degrades safely on invalid JSON")
    func jsonDetectionFormattingAndInvalidFallback() {
        let body = """
        Webhook delivery failed.
        Payload: {"status":"failed","code":502,"retries":3,"ok":false,"meta":{"region":"ap-east-1"}}
        """

        let blocks = CodeInspectorEngine.extract(textBody: body, htmlBody: nil)
        #expect(blocks.count == 1)

        let jsonBlock = blocks[0]
        #expect(jsonBlock.kind == .json)
        #expect(jsonBlock.isValidJson == true)
        #expect(jsonBlock.title == "Payload")

        let pretty = CodeInspectorEngine.prettyPrintJson(jsonBlock.rawContent)
        #expect(pretty != nil)
        #expect(pretty?.contains("\n") == true)
        #expect(pretty?.contains("\"status\" : \"failed\"") == true)

        let minified = pretty.flatMap { CodeInspectorEngine.minifyJson($0) }
        #expect(minified != nil)
        #expect(minified?.contains("\n") == false)
        #expect(CodeInspectorEngine.isValidJson(minified ?? "") == true)

        let brokenJsonText = """
        ```json
        {"broken": [1, 2,
        ```
        """
        let brokenBlocks = CodeInspectorEngine.extract(textBody: brokenJsonText, htmlBody: nil)
        #expect(brokenBlocks.count == 1)
        #expect(brokenBlocks[0].kind == .json)
        #expect(brokenBlocks[0].isValidJson == false)
        #expect(CodeInspectorEngine.prettyPrintJson(brokenBlocks[0].rawContent) == nil)
        #expect(CodeInspectorEngine.minifyJson(brokenBlocks[0].rawContent) == nil)
    }

    // MARK: - Unified Diffs & Line Tones

    @Test("Detects unified git diffs and classifies added, removed, hunk, and meta lines")
    func unifiedDiffDetectionAndTones() {
        let body = """
        Please check this patch:

        diff --git a/Sources/App.swift b/Sources/App.swift
        index 1234567..89abcdef 100644
        --- a/Sources/App.swift
        +++ b/Sources/App.swift
        @@ -10,4 +10,5 @@ struct App {
             let name = "Plume"
        -    let timeout = 5
        +    let timeout = 15
        +    let retries = 3
         }
        """

        let blocks = CodeInspectorEngine.extract(textBody: body, htmlBody: nil)
        #expect(blocks.count == 1)

        let diff = blocks[0]
        #expect(diff.kind == .diff)
        #expect(diff.languageLabel == "Diff")
        #expect(diff.title == "Sources/App.swift")

        let lines = CodeInspectorEngine.splitLines(diff.rawContent)
        #expect(CodeInspectorEngine.lineTone(line: lines[0], lineIndex: 0, block: diff) == .diffMeta)
        #expect(CodeInspectorEngine.lineTone(line: lines[4], lineIndex: 4, block: diff) == .diffHunk)
        #expect(CodeInspectorEngine.lineTone(line: lines[6], lineIndex: 6, block: diff) == .diffRemoved)
        #expect(CodeInspectorEngine.lineTone(line: lines[7], lineIndex: 7, block: diff) == .diffAdded)
    }

    // MARK: - Multi-Language Stack Traces

    @Test("Detects Rust, Swift, Python, and JS stack traces with highlighted error line indices")
    func multiLanguageStackTraceDetection() throws {
        let rustBody = """
        thread 'main' panicked at crates/plume-daemon/src/main.rs:92:13:
        called `Result::unwrap()` on an `Err` value: Timeout
        stack backtrace:
           0: std::panicking::begin_panic
                     at /rustc/src/panicking.rs:610:5
        """
        let rustBlocks = CodeInspectorEngine.extract(textBody: rustBody, htmlBody: nil)
        try #require(rustBlocks.count == 1)
        #expect(rustBlocks[0].kind == .stackTrace)
        #expect(rustBlocks[0].languageLabel == "Rust")
        #expect(rustBlocks[0].hasErrorSignal == true)
        #expect(rustBlocks[0].errorLineIndices.contains(0))

        let swiftBody = """
        Fatal error: Index out of range: file Apple/State/Store.swift, line 44
        0   PlumeApp   0x0000000104a2b3c0 Store.select + 128
        """
        let swiftBlocks = CodeInspectorEngine.extract(textBody: swiftBody, htmlBody: nil)
        try #require(swiftBlocks.count == 1)
        #expect(swiftBlocks[0].kind == .stackTrace)
        #expect(swiftBlocks[0].languageLabel == "Swift")
        #expect(swiftBlocks[0].errorLineIndices.contains(0))

        let pyBody = """
        Traceback (most recent call last):
          File "/app/worker.py", line 18, in run_job
            raise ValueError("invalid webhook signature")
        ValueError: invalid webhook signature
        """
        let pyBlocks = CodeInspectorEngine.extract(textBody: pyBody, htmlBody: nil)
        try #require(pyBlocks.count == 1)
        #expect(pyBlocks[0].kind == .stackTrace)
        #expect(pyBlocks[0].languageLabel == "Python")
        #expect(pyBlocks[0].errorLineIndices.contains(0))

        let jsBody = """
        TypeError: Cannot read properties of undefined (reading 'id')
            at processWebhook (/srv/api/webhook.ts:48:19)
            at async Router.handle (/srv/api/router.ts:112:7)
        """
        let jsBlocks = CodeInspectorEngine.extract(textBody: jsBody, htmlBody: nil)
        try #require(jsBlocks.count == 1)
        #expect(jsBlocks[0].kind == .stackTrace)
        #expect(jsBlocks[0].languageLabel == "JS/TS")
        #expect(jsBlocks[0].errorLineIndices.contains(0))
    }

    // MARK: - YAML, Shell, Deduplication & Safety Guards

    @Test("Extracts YAML and shell blocks while ignoring ordinary email headers")
    func yamlAndShellExtractionIgnoresEmailHeaders() {
        let body = """
        From: ops@example.com
        To: dev@example.com
        Subject: Deploy config

        service: plume-daemon
        replicas: 3
        region: ap-southeast-1

        $ cargo test -p plume-store
        $ swift build --package-path apple
        """

        let blocks = CodeInspectorEngine.extract(textBody: body, htmlBody: nil)
        #expect(blocks.count == 2)
        #expect(blocks[0].kind == .yaml)
        #expect(!blocks[0].rawContent.contains("From:"))
        #expect(blocks[1].kind == .shell)
    }

    @Test("Deduplicates textBody vs htmlBody, enforces maxBlocks cap, and truncates at 256 KiB")
    func deduplicationMaxBlocksAndSafetyCap() {
        let sharedJson = #"{"service":"sync","status":"ok","count":42}"#
        let text = "```json\n\(sharedJson)\n```"
        let html = "<pre><code class=\"language-json\">\(sharedJson)</code></pre>"

        let deduped = CodeInspectorEngine.extract(textBody: text, htmlBody: html)
        #expect(deduped.count == 1)

        let manyBlocks = (0..<30).map { idx in
            "```sh\necho block-\(idx)\necho done-\(idx)\n```"
        }.joined(separator: "\n\n")
        let capped = CodeInspectorEngine.extract(textBody: manyBlocks, htmlBody: nil)
        #expect(capped.count == 24)

        let hugeLine = String(repeating: "日志A", count: 90_000)
        let hugeBody = "```\n\(hugeLine)\n```"
        let bounded = CodeInspectorEngine.extract(textBody: hugeBody, htmlBody: nil)
        #expect(bounded.count == 1)
        #expect(bounded[0].byteSize <= CodeInspectorEngine.maxBlockBytes)
        #expect(bounded[0].rawContent.utf8.count <= CodeInspectorEngine.maxBlockBytes)
    }

    // MARK: - Search, Filename Sanitization, Tokenization & L10n Parity

    @Test("Filters matching line indices, tokenizes JSON, and sanitizes export filenames")
    func searchFilenameSanitizationAndJsonTokens() {
        let content = "line one\nERROR: socket closed\nline three\nerror: retry exhausted"
        let matches = CodeInspectorEngine.matchesSearch(content, query: "error")
        #expect(matches == [1, 3])
        #expect(CodeInspectorEngine.matchesSearch(content, query: "   ").isEmpty)

        let unsafeBlock = ExtractedCodeBlock(
            id: "b0",
            kind: .diff,
            title: "../../etc/passwd:patch*?",
            languageLabel: "Diff",
            rawContent: "--- a/x\n+++ b/x\n@@ -1 +1 @@\n-a\n+b"
        )
        let filename = CodeInspectorEngine.suggestedFilename(for: unsafeBlock)
        #expect(!filename.contains("/"))
        #expect(!filename.contains("\\"))
        #expect(!filename.contains(".."))
        #expect(filename.hasSuffix(".diff"))

        let tokens = CodeInspectorEngine.tokenizeJsonLine(#"  "count": 42, "ok": true"#)
        #expect(tokens.contains { $0.kind == .key && $0.text == "\"count\"" })
        #expect(tokens.contains { $0.kind == .number && $0.text == "42" })
        #expect(tokens.contains { $0.kind == .keyword && $0.text == "true" })
    }

    @Test("CodeInspectorL10n maintains 100% EN and ZH-Hans key & placeholder parity")
    func localizationKeyAndPlaceholderParity() {
        let enKeys = Set(CodeInspectorL10n.enTable.keys)
        let zhKeys = Set(CodeInspectorL10n.zhHansTable.keys)
        #expect(enKeys == zhKeys)
        #expect(!enKeys.isEmpty)

        let placeholderRegex = try! NSRegularExpression(pattern: #"%[@lld\d\.\$]+"#)
        for key in enKeys.sorted() {
            let en = CodeInspectorL10n.enTable[key] ?? ""
            let zh = CodeInspectorL10n.zhHansTable[key] ?? ""
            #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            let enMatches = placeholderRegex.matches(in: en, range: NSRange(en.startIndex..<en.endIndex, in: en))
                .compactMap { Range($0.range, in: en).map { String(en[$0]) } }
            let zhMatches = placeholderRegex.matches(in: zh, range: NSRange(zh.startIndex..<zh.endIndex, in: zh))
                .compactMap { Range($0.range, in: zh).map { String(zh[$0]) } }
            #expect(enMatches == zhMatches, "Placeholder mismatch for key \(key)")
        }

        let demoEn = CodeInspectorEngine.demoBlocks(localeCode: "en")
        let demoZh = CodeInspectorEngine.demoBlocks(localeCode: "zh-Hans")
        #expect(demoEn.count == 3)
        #expect(demoZh.count == 3)
        #expect(CodeBlockSummary(blocks: demoEn).hasErrors == true)
        #expect(!CodeInspectorEngine.demoBlocksIfApplicable(
            messageId: "work:INBOX:206",
            subject: "CI",
            senderAddress: "notifications@github.com",
            localeCode: "en",
            forceOverride: false
        ).isEmpty)
        #expect(CodeInspectorEngine.demoBlocksIfApplicable(
            messageId: "work:INBOX:207",
            subject: "Architecture Review",
            senderAddress: "calendar@example.com",
            localeCode: "en",
            forceOverride: false
        ).isEmpty)
    }
}
