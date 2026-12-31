import Foundation
import Testing
@testable import PlumeModels

@Suite("Outbound Link Inspector Engine")
struct MessageLinkInspectorEngineTests {
    @Test("cleanUrl strips tracking params while preserving meaningful query params and fragments")
    func cleanUrlStripsTrackingParams() {
        let raw = "https://docs.example.com/guide?page=3&utm_source=newsletter&utm_campaign=q1&fbclid=abc123&id=42&mc_eid=xyz#installation"
        let result = MessageLinkInspectorEngine.cleanUrl(raw)
        #expect(result.cleanUrl == "https://docs.example.com/guide?page=3&id=42#installation")
        #expect(result.strippedParams == ["utm_source", "utm_campaign", "fbclid", "mc_eid"])
    }

    @Test("cleanUrl removes query delimiter when all parameters are trackers")
    func cleanUrlRemovesEmptyQueryString() {
        let raw = "https://blog.example.com/post?gclid=1&msclkid=2&mkt_tok=3&igshid=4&_hsenc=5&_hsmi=6&spm=7&si=8&ref_src=9&ref_url=10&yclid=11&wickedid=12&oly_anon_id=13&oly_enc_id=14#top"
        let result = MessageLinkInspectorEngine.cleanUrl(raw)
        #expect(result.cleanUrl == "https://blog.example.com/post#top")
        #expect(result.strippedParams.count == 14)
    }

    @Test("cleanUrl strips additional tracker keys case-insensitively")
    func cleanUrlAdditionalTrackers() {
        let raw = "https://shop.example.com/item?SKU=99&DCLID=d1&MC_CID=m1&vero_id=v1&vero_conv=vc1&hsCtaTracking=h1"
        let result = MessageLinkInspectorEngine.cleanUrl(raw)
        #expect(result.cleanUrl == "https://shop.example.com/item?SKU=99")
        #expect(result.strippedParams.count == 5)
    }

    @Test("HTML extractor ignores non-http schemes, style/script blocks, and decodes anchor text")
    func htmlExtractionAndSchemeFiltering() {
        let html = """
        <style>/* <a href="https://ignored-style.example.com">Ignored</a> */</style>
        <script>const u = '<a href="https://ignored-script.example.com">Ignored</a>';</script>
        <p>
          <a href="mailto:team@example.com">Email us</a>
          <a href="tel:+1234567890">Call</a>
          <a href="cid:logo123">Logo</a>
          <a href="javascript:void(0)">JS</a>
          <a href="#section-2">Jump</a>
          <a href="https://swift.org/blog?utm_source=weekly&amp;lang=en"><span>Swift</span> &amp; Blog</a>
          <a href="https://example.org/banner"><img src="banner.png" alt="Banner" /></a>
        </p>
        """
        let summary = MessageLinkInspectorEngine.analyze(sanitizedHtml: html, bodyText: nil)
        #expect(summary.totalCount == 2)
        #expect(summary.shouldDisplay == true)
        #expect(summary.links[0].cleanUrl == "https://swift.org/blog?lang=en")
        #expect(summary.links[0].anchorText == "Swift & Blog")
        #expect(summary.links[0].strippedParams == ["utm_source"])
        #expect(summary.links[0].targetHost == "swift.org")
        #expect(summary.links[1].cleanUrl == "https://example.org/banner")
        #expect(summary.links[1].anchorText == "example.org")
    }

    @Test("Deduplicates links by normalized clean URL and merges HTML + plain text without double-counting mirror")
    func deduplicationAndPlainTextFallback() {
        let html = """
        <p>Read the <a href="https://example.com/release?utm_source=header">Release Notes</a></p>
        <p>Footer link: <a href="https://example.com/release?utm_source=footer">Notes</a></p>
        <p>Mirror: <a href="https://zoom.us/j/12345">https://zoom.us/j/12345</a></p>
        """
        let textBody = """
        Mirror: https://zoom.us/j/12345
        Plain only: https://docs.example.com/changelog?fbclid=999.
        """
        let summary = MessageLinkInspectorEngine.analyze(sanitizedHtml: html, bodyText: textBody)
        #expect(summary.totalCount == 3)
        #expect(summary.trackedCount == 2)
        #expect(summary.uniqueDomainCount == 3)

        let releaseLink = summary.links.first { $0.targetHost == "example.com" }
        #expect(releaseLink?.occurrenceCount == 2)
        #expect(releaseLink?.anchorText == "Release Notes")
        #expect(releaseLink?.strippedParams == ["utm_source"])

        let zoomLink = summary.links.first { $0.targetHost == "zoom.us" }
        #expect(zoomLink?.occurrenceCount == 1)

        let docsLink = summary.links.first { $0.targetHost == "docs.example.com" }
        #expect(docsLink?.cleanUrl == "https://docs.example.com/changelog")
        #expect(docsLink?.strippedParams == ["fbclid"])
    }

    @Test("Detects high-risk mismatched host, Punycode, and securityMismatches; sorts high -> caution -> clean")
    func riskClassificationAndSorting() {
        let html = """
        <p><a href="https://safe.example.com/docs?utm_source=mail">Documentation</a></p>
        <p><a href="http://legacy.example.com/login">Legacy Portal</a></p>
        <p><a href="https://bit.ly/3xDemo">Promo Link</a></p>
        <p><a href="https://xn--pypal-4ve.com/signin">Account Check</a></p>
        <p><a href="https://evil-verify.example/auth">https://www.paypal.com/security/verify</a></p>
        <p><a href="https://backend-caught.example/reset">Verify Now</a></p>
        """
        let mismatches = [
            MismatchedLink(
                displayText: "https://apple.com/support",
                href: "https://backend-caught.example/reset",
                displayHost: "apple.com",
                targetHost: "backend-caught.example"
            )
        ]
        let summary = MessageLinkInspectorEngine.analyze(
            sanitizedHtml: html,
            bodyText: nil,
            securityMismatches: mismatches
        )

        #expect(summary.totalCount == 6)
        #expect(summary.highRiskCount == 3)
        #expect(summary.cautionCount == 2)
        #expect(summary.highestRisk == .high)

        // First 3 should be high risk in appearance order
        #expect(summary.links[0].riskLevel == .high)
        #expect(summary.links[0].riskReasons.contains(.punycodeHost))

        #expect(summary.links[1].riskLevel == .high)
        #expect(summary.links[1].riskReasons.contains(.mismatchedDisplayHost))
        #expect(summary.links[1].displayHost == "www.paypal.com")

        #expect(summary.links[2].riskLevel == .high)
        #expect(summary.links[2].riskReasons.contains(.mismatchedDisplayHost))
        #expect(summary.links[2].displayHost == "apple.com")

        // Next 2 should be caution
        #expect(summary.links[3].riskLevel == .caution)
        #expect(summary.links[3].riskReasons.contains(.insecureHttp))

        #expect(summary.links[4].riskLevel == .caution)
        #expect(summary.links[4].riskReasons.contains(.urlShortener))

        // Last should be clean
        #expect(summary.links[5].riskLevel == .clean)
        #expect(summary.links[5].riskReasons.isEmpty)
    }

    @Test("Localhost HTTP is not flagged as insecureHttp and filename anchors are not flagged as mismatched host")
    func avoidsFalsePositivesOnLocalhostAndFilenames() {
        let html = """
        <p><a href="http://localhost:8080/health">Local Server</a></p>
        <p><a href="http://127.0.0.1:3000/docs">Loopback Docs</a></p>
        <p><a href="https://github.com/org/repo/blob/main/README.md">README.md</a></p>
        <p><a href="https://www.example.com/home">example.com</a></p>
        """
        let summary = MessageLinkInspectorEngine.analyze(sanitizedHtml: html, bodyText: nil)
        #expect(summary.totalCount == 4)
        #expect(summary.highRiskCount == 0)
        #expect(summary.cautionCount == 0)
        #expect(summary.highestRisk == .clean)
    }

    @Test("Markdown export outputs sanitized URLs in EN and ZH-Hans")
    func markdownExportFormat() {
        let html = """
        <p><a href="https://example.com/report?utm_source=nl&amp;id=9">Q1 Report</a></p>
        <p><a href="https://evil.example/login">https://bank.example/login</a></p>
        """
        let summary = MessageLinkInspectorEngine.analyze(sanitizedHtml: html, bodyText: nil)

        let enMd = MessageLinkInspectorEngine.exportMarkdown(
            summary: summary,
            subject: "Weekly Digest",
            localeCode: "en"
        )
        #expect(enMd.contains("## Outbound Links — Weekly Digest"))
        #expect(enMd.contains("[Q1 Report](https://example.com/report?id=9)"))
        #expect(!enMd.contains("utm_source"))
        #expect(enMd.contains("HIGH RISK"))

        let zhMd = MessageLinkInspectorEngine.exportMarkdown(
            summary: summary,
            subject: "每周简报",
            localeCode: "zh-Hans"
        )
        #expect(zhMd.contains("## 外链审计清单 — 每周简报"))
        #expect(zhMd.contains("高风险"))
    }

    @Test("EN and ZH-Hans localization tables have 100% key parity and non-empty values")
    func localizationParityAndDemoData() {
        let enKeys = Set(MessageLinkInspectorL10n.enTable.keys)
        let zhKeys = Set(MessageLinkInspectorL10n.zhHansTable.keys)
        #expect(!enKeys.isEmpty)
        #expect(enKeys == zhKeys)

        for key in enKeys {
            let enVal = MessageLinkInspectorL10n.enTable[key] ?? ""
            let zhVal = MessageLinkInspectorL10n.zhHansTable[key] ?? ""
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }

        #expect(MessageLinkInspectorL10n.pillLabel(count: 1, localeCode: "en") == "1 link")
        #expect(MessageLinkInspectorL10n.pillLabel(count: 4, localeCode: "en") == "4 links")
        #expect(MessageLinkInspectorL10n.pillLabel(count: 4, localeCode: "zh-Hans") == "4 个外链")

        #expect(MessageLinkInspectorDemoData.demoHtmlBody(for: "gmail:INBOX:105", localeCode: "en") != nil)
        #expect(MessageLinkInspectorDemoData.demoHtmlBody(for: "gmail:INBOX:105", localeCode: "zh-Hans") != nil)
    }
}
