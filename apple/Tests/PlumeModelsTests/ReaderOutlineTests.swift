import Foundation
import Testing
@testable import PlumeModels

@Suite("Reader Outline & Reading Time")
struct ReaderOutlineTests {
    @Test("Pure English reading time calculation and banner threshold")
    func englishReadingTimeAndThreshold() {
        let shortText = Array(repeating: "hello", count: 40).joined(separator: " ")
        let shortSummary = ReaderOutlineExtractor.analyze(sanitizedHtml: nil, bodyText: shortText)
        #expect(shortSummary.wordCount == 40)
        #expect(shortSummary.cjkCharCount == 0)
        #expect(shortSummary.estimatedMinutes == 1)
        #expect(shortSummary.shouldDisplay == false)

        let longText = Array(repeating: "architecture", count: 440).joined(separator: " ")
        let longSummary = ReaderOutlineExtractor.analyze(sanitizedHtml: nil, bodyText: longText)
        #expect(longSummary.wordCount == 440)
        #expect(longSummary.cjkCharCount == 0)
        #expect(longSummary.estimatedMinutes == 2)
        #expect(longSummary.shouldDisplay == true)
    }

    @Test("Pure Chinese reading time uses 400 CPM")
    func chineseReadingTime() {
        let eightHundredChars = String(repeating: "阅", count: 800)
        let summary = ReaderOutlineExtractor.analyze(sanitizedHtml: nil, bodyText: eightHundredChars)
        #expect(summary.wordCount == 0)
        #expect(summary.cjkCharCount == 800)
        #expect(summary.estimatedMinutes == 2)
        #expect(summary.shouldDisplay == true)
    }

    @Test("Mixed English and Chinese counting handles adjacent CJK and Latin tokens")
    func mixedLanguageCounting() {
        let text = "使用SwiftUI开发macOS应用，配合Rust异步引擎。"
        let counts = ReaderOutlineExtractor.countWordsAndCjkChars(in: text)
        #expect(counts.wordCount == 3) // SwiftUI, macOS, Rust
        #expect(counts.cjkCharCount == 12) // 使用, 开发, 应用，配合, 异步引擎
    }

    @Test("HTML analyzer strips style/script blocks and extracts h1-h4 with nested tags and entities")
    func htmlHeadingExtractionAndStripping() {
        let html = """
        <style>body { color: red; } /* <h1>Ignored</h1> */ .x { font-size: 14px; }</style>
        <script>const hidden = "<h2>Also Ignored</h2>";</script>
        <!-- <h3>Commented Out</h3> -->
        <h1 class="title">Welcome &amp; Overview</h1>
        <p>Intro paragraph with some words.</p>
        <h2><span>Core</span> <a href="https://example.com">Architecture</a> &mdash; v2</h2>
        <h3>   </h3>
        <h3>***</h3>
        <h4>Details &ldquo;Phase 1&rdquo;</h4>
        """
        let summary = ReaderOutlineExtractor.analyze(sanitizedHtml: html, bodyText: "fallback")
        #expect(summary.sourceKind == .html)
        #expect(summary.headings.count == 3)
        #expect(summary.shouldDisplay == true)

        #expect(summary.headings[0] == ReaderOutlineHeading(anchorId: "plume-outline-0", level: 1, title: "Welcome & Overview"))
        #expect(summary.headings[1] == ReaderOutlineHeading(anchorId: "plume-outline-1", level: 2, title: "Core Architecture — v2"))
        #expect(summary.headings[2] == ReaderOutlineHeading(anchorId: "plume-outline-2", level: 4, title: "Details “Phase 1”"))
        // Style/script CSS tokens must not inflate wordCount
        #expect(summary.wordCount < 20)
    }

    @Test("HTML heading extraction caps at 40 items and truncates overlong titles")
    func htmlHeadingCapAndTruncation() {
        let longTitle = String(repeating: "A", count: 160)
        var html = "<h1>\(longTitle)</h1>"
        for i in 1...50 {
            html += "<h2>Section \(i)</h2>"
        }
        let summary = ReaderOutlineExtractor.analyze(sanitizedHtml: html, bodyText: "")
        #expect(summary.headings.count == 40)
        #expect(summary.headings[0].title.count == 120)
        #expect(summary.headings[0].title.hasSuffix("…"))
        #expect(summary.headings[39].anchorId == "plume-outline-39")
        #expect(summary.headings[39].title == "Section 39")
    }

    @Test("injectOutlineAnchors preserves existing attributes, matches extracted anchors, and is idempotent")
    func injectOutlineAnchorsIdempotency() {
        let html = """
        <h1 id="hero" style="color:#111">Overview</h1>
        <h2>   </h2>
        <h2 class="sub">Architecture</h2>
        <h3 data-plume-outline="plume-outline-2">Pre-anchored</h3>
        """
        let summary = ReaderOutlineExtractor.analyze(sanitizedHtml: html, bodyText: "")
        #expect(summary.headings.map(\.anchorId) == ["plume-outline-0", "plume-outline-1", "plume-outline-2"])

        let once = ReaderOutlineExtractor.injectOutlineAnchors(into: html)
        #expect(once.contains(#"<h1 id="hero" style="color:#111" data-plume-outline="plume-outline-0">Overview</h1>"#))
        #expect(once.contains(#"<h2 class="sub" data-plume-outline="plume-outline-1">Architecture</h2>"#))
        #expect(once.contains(#"<h3 data-plume-outline="plume-outline-2">Pre-anchored</h3>"#))
        // Empty heading skipped in both analyze and inject
        #expect(!once.contains("plume-outline-3"))

        let twice = ReaderOutlineExtractor.injectOutlineAnchors(into: once)
        #expect(twice == once)
    }

    @Test("Plain-text Markdown and section headings extract as read-only preview")
    func plainTextOutlineExtraction() {
        let md = """
        # Weekly Engineering Digest

        ```swift
        // # Not a heading inside code fence
        let x = 1
        ```

        ## 1. Sync Engine

        ### 1.1 WAL Compaction

        ACTION ITEMS
        Please review by Friday.
        """
        let summary = ReaderOutlineExtractor.analyze(sanitizedHtml: nil, bodyText: md)
        #expect(summary.sourceKind == .plainText)
        #expect(summary.hasNavigableAnchors == false)
        #expect(summary.shouldDisplay == true)
        #expect(summary.headings.map(\.title) == [
            "Weekly Engineering Digest",
            "1. Sync Engine",
            "1.1 WAL Compaction",
            "ACTION ITEMS",
        ])
        #expect(summary.headings.map(\.level) == [1, 2, 3, 2])
    }

    @Test("Anchor validation rejects injection payloads")
    func anchorIdValidation() {
        #expect(ReaderOutlineExtractor.isValidAnchorId("plume-outline-0"))
        #expect(ReaderOutlineExtractor.isValidAnchorId("plume-outline-39"))
        #expect(ReaderOutlineExtractor.anchorIndex(from: "plume-outline-12") == 12)

        #expect(!ReaderOutlineExtractor.isValidAnchorId("plume-outline-"))
        #expect(!ReaderOutlineExtractor.isValidAnchorId("plume-outline-0\"];alert(1)//"))
        #expect(!ReaderOutlineExtractor.isValidAnchorId("other-0"))
        #expect(ReaderOutlineExtractor.anchorIndex(from: "plume-outline-abc") == nil)
    }

    @Test("EN and ZH-Hans localization tables have 100% key parity and non-empty values")
    func localizationParity() {
        let enKeys = Set(ReaderOutlineL10n.enTable.keys)
        let zhKeys = Set(ReaderOutlineL10n.zhHansTable.keys)
        #expect(!enKeys.isEmpty)
        #expect(enKeys == zhKeys)

        for key in enKeys {
            let enVal = ReaderOutlineL10n.enTable[key] ?? ""
            let zhVal = ReaderOutlineL10n.zhHansTable[key] ?? ""
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }

        let sample = ReaderOutlineSummary(
            estimatedMinutes: 3,
            wordCount: 420,
            cjkCharCount: 0,
            headings: [
                ReaderOutlineHeading(anchorId: "plume-outline-0", level: 1, title: "Intro"),
                ReaderOutlineHeading(anchorId: "plume-outline-1", level: 2, title: "Details"),
            ],
            shouldDisplay: true,
            sourceKind: .html
        )
        #expect(ReaderOutlineL10n.pillLabel(for: sample, localeCode: "en") == "3 min read · 2 sections")
        #expect(ReaderOutlineL10n.pillLabel(for: sample, localeCode: "zh-Hans") == "约 3 分钟 · 2 个小节")
        #expect(!ReaderOutlineDemoData.demoHtmlBody(for: "work:INBOX:201", localeCode: "en")!.isEmpty)
        #expect(!ReaderOutlineDemoData.demoHtmlBody(for: "work:INBOX:201", localeCode: "zh-Hans")!.isEmpty)
    }
}
