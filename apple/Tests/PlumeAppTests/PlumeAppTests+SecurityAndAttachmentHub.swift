import Darwin
import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumeClient

@Test func securityModelsDecodeFullReportAndLegacyMessageDetail() throws {
    let fullReportJson = """
    {
      "auth": { "spf": "fail", "dkim": "fail", "dmarc": "fail" },
      "reply_to": "verify-collect@free-mail.example",
      "risk_level": "high",
      "signals": [
        { "kind": "dmarc_fail", "severity": "high", "detail": "DMARC authentication failed" },
        { "kind": "display_name_spoof", "severity": "high", "detail": "Sender display name impersonates PayPal" }
      ],
      "mismatched_links": [
        {
          "display_text": "https://www.paypal.com/security/verify",
          "href": "https://evil-verify.example/auth",
          "display_host": "www.paypal.com",
          "target_host": "evil-verify.example"
        }
      ],
      "blocked_tracker_count": 2,
      "tracker_hosts": ["track.evil-verify.example"]
    }
    """.data(using: .utf8)!

    let report = try JSONDecoder().decode(MessageSecurityReport.self, from: fullReportJson)
    #expect(report.auth.spf == .fail)
    #expect(report.auth.dkim == .fail)
    #expect(report.auth.dmarc == .fail)
    #expect(report.auth.hasAnyResult == true)
    #expect(report.replyTo == "verify-collect@free-mail.example")
    #expect(report.riskLevel == .high)
    #expect(report.signals.count == 2)
    #expect(report.signals[0].kind == .dmarcFail)
    #expect(report.signals[1].kind == .displayNameSpoof)
    #expect(report.mismatchedLinks.count == 1)
    #expect(report.mismatchedLinks[0].displayHost == "www.paypal.com")
    #expect(report.mismatchedLinks[0].targetHost == "evil-verify.example")
    #expect(report.blockedTrackerCount == 2)
    #expect(report.trackerHosts == ["track.evil-verify.example"])

    // Legacy MessageDetail JSON without "security" field must decode cleanly to .empty
    let legacyDetailJson = """
    {
      "summary": {
        "id": "gmail:INBOX:200",
        "account_id": "gmail",
        "folder_path": "INBOX",
        "uid": 200,
        "thread_id": "t200",
        "subject": "Weekly sync",
        "from": { "name": "Alice", "address": "alice@company.com" },
        "to": [{ "address": "me@company.com" }],
        "date_ts": 1735276800,
        "snippet": "See you at 2pm",
        "is_read": true,
        "is_starred": false,
        "is_draft": false,
        "has_attachments": false,
        "needs_reply": false
      },
      "cc": [],
      "references": [],
      "text_body": "See you at 2pm",
      "blocked_remote_count": 0,
      "remote_allowed": false,
      "sender_trusted": false,
      "attachments": []
    }
    """.data(using: .utf8)!

    let legacyDetail = try JSONDecoder().decode(MessageDetail.self, from: legacyDetailJson)
    #expect(legacyDetail.security == .empty)
    #expect(legacyDetail.security.riskLevel == .none)
    #expect(legacyDetail.security.auth.hasAnyResult == false)
    #expect(legacyDetail.security.blockedTrackerCount == 0)

    // Modern MessageDetail JSON with "security" embedded
    let modernDetailJson = """
    {
      "summary": {
        "id": "gmail:INBOX:109",
        "account_id": "gmail",
        "folder_path": "INBOX",
        "uid": 109,
        "thread_id": "t109",
        "subject": "Urgent: Verify your PayPal account",
        "from": { "name": "PayPal Security", "address": "alert@xn--paypl-9za.example" },
        "to": [{ "address": "me@gmail.com" }],
        "date_ts": 1735276800,
        "snippet": "Verify now",
        "is_read": false,
        "is_starred": false,
        "is_draft": false,
        "has_attachments": false,
        "needs_reply": false
      },
      "cc": [],
      "references": [],
      "text_body": "Verify now",
      "blocked_remote_count": 2,
      "remote_allowed": false,
      "sender_trusted": false,
      "attachments": [],
      "security": {
        "auth": { "spf": "fail", "dkim": "none", "dmarc": "fail" },
        "reply_to": "collect@free-mail.example",
        "risk_level": "high",
        "signals": [
          { "kind": "dmarc_fail", "severity": "high", "detail": "DMARC failed" },
          { "kind": "punycode_or_homograph", "severity": "high", "detail": "Punycode sender" }
        ],
        "mismatched_links": [
          {
            "display_text": "https://www.paypal.com/security/verify",
            "href": "https://evil-verify.example/auth",
            "display_host": "www.paypal.com",
            "target_host": "evil-verify.example"
          }
        ],
        "blocked_tracker_count": 2,
        "tracker_hosts": ["track.evil-verify.example"]
      }
    }
    """.data(using: .utf8)!

    let modernDetail = try JSONDecoder().decode(MessageDetail.self, from: modernDetailJson)
    #expect(modernDetail.security.riskLevel == .high)
    #expect(modernDetail.security.auth.spf == .fail)
    #expect(modernDetail.security.auth.dkim == .none)
    #expect(modernDetail.security.blockedTrackerCount == 2)
    #expect(modernDetail.security.mismatchedLinks.count == 1)
}

@Test func suspiciousLinkInterceptorDetectsMismatchesAndPunycode() throws {
    let mismatched = [
        MismatchedLink(
            displayText: "https://www.paypal.com/security/verify",
            href: "https://evil-verify.example/auth?token=123",
            displayHost: "www.paypal.com",
            targetHost: "evil-verify.example"
        )
    ]

    // 1. Exact href match triggers mismatchedLink warning
    let exactUrl = try #require(URL(string: "https://evil-verify.example/auth?token=123"))
    let exactWarning = SuspiciousLinkInterceptor.evaluate(url: exactUrl, mismatchedLinks: mismatched)
    #expect(exactWarning != nil)
    if case .mismatchedLink(let displayText, let displayHost) = exactWarning?.reason {
        #expect(displayText == "https://www.paypal.com/security/verify")
        #expect(displayHost == "www.paypal.com")
    } else {
        Issue.record("Expected mismatchedLink warning, got \(String(describing: exactWarning))")
    }
    #expect(exactWarning?.targetHost == "evil-verify.example")

    // 2. Query/trailing-slash normalized match still triggers mismatchedLink warning
    let normalizedUrl = try #require(URL(string: "https://EVIL-VERIFY.EXAMPLE/auth/?token=123"))
    let normalizedWarning = SuspiciousLinkInterceptor.evaluate(url: normalizedUrl, mismatchedLinks: mismatched)
    #expect(normalizedWarning?.targetHost == "evil-verify.example")
    if case .mismatchedLink = normalizedWarning?.reason {
        // expected
    } else {
        Issue.record("Expected normalized mismatchedLink warning")
    }

    // 3. Punycode host triggers punycodeHost warning even with empty mismatchedLinks
    let punycodeUrl = try #require(URL(string: "https://login.xn--pple-43d.com/verify"))
    let punycodeWarning = SuspiciousLinkInterceptor.evaluate(url: punycodeUrl, mismatchedLinks: [])
    #expect(punycodeWarning != nil)
    #expect(punycodeWarning?.reason == .punycodeHost)
    #expect(punycodeWarning?.targetHost == "login.xn--pple-43d.com")

    // 4. Safe HTTPS and mailto links pass through without interception
    let safeUrl = try #require(URL(string: "https://github.com/plume-mail/plume"))
    #expect(SuspiciousLinkInterceptor.evaluate(url: safeUrl, mismatchedLinks: mismatched) == nil)
    let mailtoUrl = try #require(URL(string: "mailto:support@xn--pple-43d.com"))
    #expect(SuspiciousLinkInterceptor.evaluate(url: mailtoUrl, mismatchedLinks: mismatched) == nil)
}

@Test func suspiciousLinkInterceptorCatchesUserinfoUnicodeHomographsAndUnparseableHrefFallback() throws {
    // 1. URL userinfo spoofing MUST be intercepted even with empty mismatchedLinks
    let userinfoUrl = try #require(URL(string: "https://www.paypal.com@evil.com/login"))
    let userinfoWarning = SuspiciousLinkInterceptor.evaluate(url: userinfoUrl, mismatchedLinks: [])
    #expect(userinfoWarning != nil)
    #expect(userinfoWarning?.targetHost == "evil.com")
    if case .mismatchedLink(_, let displayHost) = userinfoWarning?.reason {
        #expect(displayHost == "www.paypal.com")
    } else {
        Issue.record("Expected mismatchedLink warning for URL userinfo spoof, got \(String(describing: userinfoWarning))")
    }

    let passwordOnlyUrl = try #require(URL(string: "https://:secret@evil.com/login"))
    let passwordWarning = SuspiciousLinkInterceptor.evaluate(url: passwordOnlyUrl, mismatchedLinks: [])
    #expect(passwordWarning != nil)
    #expect(passwordWarning?.targetHost == "evil.com")

    // 2. Raw Unicode whole-script Cyrillic homograph host ("аррӏе.com") MUST be intercepted
    let cyrillicHost = "\u{0430}\u{0440}\u{0440}\u{04CF}\u{0435}.com"
    var cyrillicComponents = URLComponents()
    cyrillicComponents.scheme = "https"
    cyrillicComponents.host = cyrillicHost
    cyrillicComponents.path = "/login"
    let unicodeHomographUrl = try #require(cyrillicComponents.url)
    let homographWarning = SuspiciousLinkInterceptor.evaluate(url: unicodeHomographUrl, mismatchedLinks: [])
    #expect(homographWarning != nil)
    #expect(homographWarning?.reason == .punycodeHost)

    // 3. Fallback to targetHost comparison when URL(string: link.href) returns nil
    let badHref = "https://evil-fallback.example:abc/auth"
    #expect(URL(string: badHref) == nil)
    let unparseableMismatch = [
        MismatchedLink(
            displayText: "https://www.paypal.com/verify",
            href: badHref,
            displayHost: "www.paypal.com",
            targetHost: "evil-fallback.example"
        )
    ]
    let clickedUrl = try #require(URL(string: "https://evil-fallback.example/auth"))
    let fallbackWarning = SuspiciousLinkInterceptor.evaluate(url: clickedUrl, mismatchedLinks: unparseableMismatch)
    #expect(fallbackWarning != nil)
    if case .mismatchedLink(_, let displayHost) = fallbackWarning?.reason {
        #expect(displayHost == "www.paypal.com")
    } else {
        Issue.record("Expected fallback mismatchedLink warning, got \(String(describing: fallbackWarning))")
    }
}

@Test func emailWebViewNavigationPolicyFailsClosedOnUnsafeSchemesAndInterceptsSuspiciousLinks() throws {
    let mismatched = [
        MismatchedLink(
            displayText: "https://www.paypal.com/verify",
            href: "https://evil.example/auth",
            displayHost: "www.paypal.com",
            targetHost: "evil.example"
        )
    ]

    // 1. Initial loadHTMLString (`about:blank` / `about:blank#anchor`) is allowed when not linkActivated
    let aboutBlank = try #require(URL(string: "about:blank"))
    let aboutAnchor = try #require(URL(string: "about:blank#section1"))
    #expect(EmailWebViewNavigationPolicy.decide(url: aboutBlank, isLinkActivated: false, mismatchedLinks: mismatched) == .allowInWebView)
    #expect(EmailWebViewNavigationPolicy.decide(url: aboutAnchor, isLinkActivated: false, mismatchedLinks: mismatched) == .allowInWebView)

    // 2. Non-about schemes outside linkActivated MUST fail closed (.cancel)
    for unsafeUrlStr in [
        "data:text/html,<h1>Phish</h1>",
        "javascript:alert(1)",
        "file:///etc/passwd",
        "ftp://evil.example/file",
        "https://evil.example/redirect",
    ] {
        let u = try #require(URL(string: unsafeUrlStr))
        #expect(
            EmailWebViewNavigationPolicy.decide(url: u, isLinkActivated: false, mismatchedLinks: mismatched) == .cancel,
            "non-link navigation to \(unsafeUrlStr) must cancel"
        )
    }
    #expect(EmailWebViewNavigationPolicy.decide(url: nil, isLinkActivated: false, mismatchedLinks: mismatched) == .cancel)

    // 3. Link clicks on data:, cid:, javascript:, file:, ftp:, about: MUST fail closed (.cancel)
    for unsafeClick in [
        "data:text/html,<h1>Phish</h1>",
        "cid:part1",
        "javascript:alert(1)",
        "file:///etc/passwd",
        "ftp://evil.example/file",
        "about:blank",
    ] {
        let u = try #require(URL(string: unsafeClick))
        #expect(
            EmailWebViewNavigationPolicy.decide(url: u, isLinkActivated: true, mismatchedLinks: mismatched) == .cancel,
            "linkActivated to \(unsafeClick) must cancel"
        )
    }

    // 4. Suspicious link click MUST return .interceptSuspicious (never .openExternal or .allowInWebView)
    let phishUrl = try #require(URL(string: "https://www.paypal.com@evil.example/login"))
    let phishDecision = EmailWebViewNavigationPolicy.decide(url: phishUrl, isLinkActivated: true, mismatchedLinks: mismatched)
    if case .interceptSuspicious(let warning) = phishDecision {
        #expect(warning.targetHost == "evil.example")
    } else {
        Issue.record("Expected .interceptSuspicious, got \(phishDecision)")
    }

    // 5. Safe http/https/mailto link clicks return .openExternal
    let safeHttps = try #require(URL(string: "https://github.com/plume-mail/plume"))
    let safeMailto = try #require(URL(string: "mailto:support@example.com"))
    #expect(EmailWebViewNavigationPolicy.decide(url: safeHttps, isLinkActivated: true, mismatchedLinks: mismatched) == .openExternal(safeHttps))
    #expect(EmailWebViewNavigationPolicy.decide(url: safeMailto, isLinkActivated: true, mismatchedLinks: mismatched) == .openExternal(safeMailto))
}

@Test func attachmentHubModelsDecodeContractAndLegacyCountsAndLaunchOptions() throws {
    // 1. AttachmentCategory raw values, RPC filter, icons, and EN/ZH localization
    #expect(AttachmentCategory.all.rawValue == "all")
    #expect(AttachmentCategory.pdfInvoice.rawValue == "pdf_invoice")
    #expect(AttachmentCategory.images.rawValue == "images")
    #expect(AttachmentCategory.documents.rawValue == "documents")
    #expect(AttachmentCategory.archives.rawValue == "archives")
    #expect(AttachmentCategory.other.rawValue == "other")

    #expect(AttachmentCategory.all.rpcCategoryFilter == nil)
    #expect(AttachmentCategory.pdfInvoice.rpcCategoryFilter == "pdf_invoice")
    #expect(AttachmentCategory.images.rpcCategoryFilter == "images")

    for cat in AttachmentCategory.allCases {
        #expect(!cat.systemImage.isEmpty)
        for locale in AppLanguage.supportedLocaleCodes {
            let label = cat.localizedTitle(localeCode: locale)
            #expect(!label.hasPrefix("attachments.category."), "Missing localization for \(cat.rawValue) in \(locale)")
            #expect(!label.isEmpty)
        }
    }

    // 2. IndexedAttachmentItem decoding from locked RPC JSON contract
    let itemJson = """
    {
      "message_id": "gmail:INBOX:110",
      "account_id": "gmail",
      "part_id": "stripe-receipt-pdf",
      "filename": "Stripe-Receipt-2026-12.pdf",
      "content_type": "application/pdf",
      "size_bytes": 12480,
      "category": "pdf_invoice",
      "is_inline": false,
      "sender_name": "Stripe Billing",
      "sender_addr": "billing@stripe.com",
      "subject": "Your Stripe receipt for December 2026",
      "message_date_ts": 1798550000
    }
    """
    let item = try JSONDecoder().decode(IndexedAttachmentItem.self, from: Data(itemJson.utf8))
    #expect(item.id == "gmail:INBOX:110::stripe-receipt-pdf")
    #expect(item.messageId == "gmail:INBOX:110")
    #expect(item.accountId == "gmail")
    #expect(item.partId == "stripe-receipt-pdf")
    #expect(item.filename == "Stripe-Receipt-2026-12.pdf")
    #expect(item.contentType == "application/pdf")
    #expect(item.sizeBytes == 12480)
    #expect(item.category == .pdfInvoice)
    #expect(item.isInline == false)
    #expect(item.senderName == "Stripe Billing")
    #expect(item.senderAddr == "billing@stripe.com")
    #expect(item.displaySender == "Stripe Billing")
    #expect(item.subject == "Your Stripe receipt for December 2026")
    #expect(item.messageDateTs == 1_798_550_000)
    #expect(!item.formattedSize.isEmpty)

    // 3. Path traversal sanitization helper for QuickLook temp cache
    #expect(AttachmentCachePathSanitizer.safeFilename("../../etc/passwd", fallbackPartId: "p1") == "passwd")
    #expect(AttachmentCachePathSanitizer.safeFilename("..", fallbackPartId: "p1") == "attachment-p1")
    #expect(AttachmentCachePathSanitizer.safeFilename("   ", fallbackPartId: "p/2") == "attachment-p_2")
    #expect(!AttachmentCachePathSanitizer.safeDirectorySegment("gmail:INBOX/../110").contains(".."))
    #expect(!AttachmentCachePathSanitizer.safeDirectorySegment("gmail:INBOX/../110").contains("/"))

    // 4. SmartFolder.attachments
    #expect(SmartFolder.attachments.rawValue == "attachments")
    #expect(SmartFolder.attachments.systemImage == "paperclip")
    for locale in AppLanguage.supportedLocaleCodes {
        let title = SmartFolder.attachments.localizedTitle(localeCode: locale)
        #expect(!title.hasPrefix("smart_folder."))
        #expect(!title.isEmpty)
    }

    // 5. SmartFolderCounts decoding with and without legacy-omitted `attachments`
    let countsWithAttachmentsJson = """
    {
      "unified_inbox": 3, "needs_reply": 1, "follow_up": 0, "snoozed": 0,
      "verification_codes": 2, "starred": 1, "scheduled": 0, "drafts": 0,
      "temp_mail": 1, "subscriptions": 4, "attachments": 7
    }
    """
    let countsWith = try JSONDecoder().decode(SmartFolderCounts.self, from: Data(countsWithAttachmentsJson.utf8))
    #expect(countsWith.attachments == 7)

    let legacyCountsJson = """
    {
      "unified_inbox": 3, "needs_reply": 1, "follow_up": 0, "snoozed": 0,
      "verification_codes": 2, "starred": 1, "scheduled": 0, "drafts": 0,
      "temp_mail": 1
    }
    """
    let legacyCounts = try JSONDecoder().decode(SmartFolderCounts.self, from: Data(legacyCountsJson.utf8))
    #expect(legacyCounts.attachments == 0)

    // 6. Launch options: --view attachments / attachment / receipts
    #expect(PlumeLaunchOptions.parse(arguments: ["PlumeApp", "--view", "attachments"], environment: [:]).smartFolder == .attachments)
    #expect(PlumeLaunchOptions.parse(arguments: ["PlumeApp", "--view", "attachment"], environment: [:]).smartFolder == .attachments)
    #expect(PlumeLaunchOptions.parse(arguments: ["PlumeApp", "--view", "receipts"], environment: [:]).smartFolder == .attachments)
    #expect(PlumeLaunchOptions.parse(arguments: ["PlumeApp"], environment: ["PLUME_VIEW": "receipts"]).smartFolder == .attachments)
}

@Test func plumeApiClientUnixSocketRoundTripsAttachmentsListContract() async throws {
    let sockPath = "/tmp/plume-att-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    defer { Darwin.close(listenFd) }

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(sockPath.utf8)
    withUnsafeMutableBytes(of: &addr.sun_path) { buf in
        for (i, b) in pathBytes.enumerated() { buf[i] = b }
        buf[pathBytes.count] = 0
    }
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    #expect(bindRes == 0)
    #expect(Darwin.listen(listenFd, 4) == 0)

    final class CaptureBox: @unchecked Sendable {
        let lock = NSLock()
        var requests: [(method: String, params: [String: Any])] = []
        var completion: (() -> Void)?
        var finished = false

        func record(method: String, params: [String: Any]) {
            lock.lock()
            requests.append((method, params))
            lock.unlock()
        }

        func snapshotRequests() -> [(method: String, params: [String: Any])] {
            lock.lock()
            defer { lock.unlock() }
            return requests
        }

        func markFinished() {
            lock.lock()
            finished = true
            let cb = completion
            completion = nil
            lock.unlock()
            cb?()
        }

        func waitFinished() async {
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                lock.lock()
                if finished {
                    lock.unlock()
                    cont.resume()
                    return
                }
                completion = { cont.resume() }
                lock.unlock()
            }
        }
    }
    let box = CaptureBox()

    DispatchQueue.global(qos: .userInitiated).async {
        defer { box.markFinished() }
        for _ in 0..<2 {
            var pfd = pollfd(fd: listenFd, events: Int16(POLLIN), revents: 0)
            guard Darwin.poll(&pfd, 1, 30_000) > 0 else { return }

            let conn = Darwin.accept(listenFd, nil, nil)
            guard conn >= 0 else { return }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                var rpfd = pollfd(fd: conn, events: Int16(POLLIN), revents: 0)
                guard Darwin.poll(&rpfd, 1, 10_000) > 0 else { break }
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String else {
                return
            }
            let params = reqObj["params"] as? [String: Any] ?? [:]
            box.record(method: method, params: params)

            let resultObj: [[String: Any]] = [
                [
                    "message_id": "gmail:INBOX:110",
                    "account_id": "gmail",
                    "part_id": "stripe-receipt-pdf",
                    "filename": "Stripe-Receipt-2026-12.pdf",
                    "content_type": "application/pdf",
                    "size_bytes": 12480,
                    "category": "pdf_invoice",
                    "is_inline": false,
                    "sender_name": "Stripe Billing",
                    "sender_addr": "billing@stripe.com",
                    "subject": "Your Stripe receipt for December 2026",
                    "message_date_ts": 1_798_550_000,
                ]
            ]
            let respObj: [String: Any] = ["id": id, "result": resultObj]
            if let respData = try? JSONSerialization.data(withJSONObject: respObj) {
                var line = respData
                line.append(0x0A)
                line.withUnsafeBytes { buf in
                    if let base = buf.baseAddress {
                        _ = Darwin.write(conn, base, buf.count)
                    }
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let filtered = try await client.listAttachments(
        category: .pdfInvoice,
        accountId: "gmail",
        query: "stripe",
        limit: 25,
        offset: 5
    )
    let all = try await client.listAttachments(category: .all)
    await box.waitFinished()

    #expect(filtered.count == 1)
    #expect(filtered[0].filename == "Stripe-Receipt-2026-12.pdf")
    #expect(filtered[0].category == .pdfInvoice)
    #expect(all.count == 1)

    let reqs = box.snapshotRequests()

    #expect(reqs.count == 2)
    #expect(reqs[0].method == "attachments.list")
    #expect(reqs[0].params["category"] as? String == "pdf_invoice")
    #expect(reqs[0].params["account_id"] as? String == "gmail")
    #expect(reqs[0].params["query"] as? String == "stripe")
    #expect(reqs[0].params["limit"] as? Int == 25)
    #expect(reqs[0].params["offset"] as? Int == 5)

    #expect(reqs[1].method == "attachments.list")
    #expect(reqs[1].params["category"] == nil || reqs[1].params["category"] is NSNull)
}

@Test func attachmentCachePathSanitizerPreventsCollisionsAndUnsafeFilenames() {
    // 1. >80-char message IDs sharing identical 80+ char prefix MUST produce distinct segments
    let sharedPrefix = String(repeating: "a", count: 85)
    let segA = AttachmentCachePathSanitizer.safeDirectorySegment(messageId: "\(sharedPrefix)-one", partId: "1.2")
    let segB = AttachmentCachePathSanitizer.safeDirectorySegment(messageId: "\(sharedPrefix)-two", partId: "1.2")
    #expect(segA != segB)
    #expect(segA == AttachmentCachePathSanitizer.safeDirectorySegment(messageId: "\(sharedPrefix)-one", partId: "1.2"))
    #expect(!segA.contains("/") && !segA.contains(".."))

    // 2. Punctuation variants MUST NOT collide
    let puncA = AttachmentCachePathSanitizer.safeDirectorySegment(messageId: "gmail:INBOX:10", partId: "1.2")
    let puncB = AttachmentCachePathSanitizer.safeDirectorySegment(messageId: "gmail/INBOX/10", partId: "1.2")
    let puncC = AttachmentCachePathSanitizer.safeDirectorySegment(messageId: "gmail_INBOX_10", partId: "1.2")
    #expect(Set([puncA, puncB, puncC]).count == 3)

    // 3. Leading dot stripping prevents hidden dotfiles
    #expect(AttachmentCachePathSanitizer.safeFilename(".env", fallbackPartId: "p1") == "env")
    #expect(AttachmentCachePathSanitizer.safeFilename("..hidden", fallbackPartId: "p1") == "hidden")
    #expect(AttachmentCachePathSanitizer.safeFilename("...", fallbackPartId: "p1") == "attachment-p1")
    #expect(AttachmentCachePathSanitizer.safeFilename(". .secret.txt", fallbackPartId: "p1") == "secret.txt")

    // 4. Colon and ASCII control scalars (0x00...0x1F, 0x7F) are sanitized
    let unsafeChars = AttachmentCachePathSanitizer.safeFilename("foo:bar\u{0001}baz\u{001F}qux\u{007F}.pdf", fallbackPartId: "p1")
    #expect(!unsafeChars.contains(":"))
    #expect(unsafeChars.unicodeScalars.allSatisfy { !($0.value <= 0x1F || $0.value == 0x7F) })
    #expect(unsafeChars.hasSuffix(".pdf"))

    // 5. UTF-8 byte length bounded to <= 200 bytes while preserving extension (ASCII & CJK)
    let longAscii = String(repeating: "x", count: 300) + ".pdf"
    let safeLongAscii = AttachmentCachePathSanitizer.safeFilename(longAscii, fallbackPartId: "p1")
    #expect(safeLongAscii.utf8.count <= 200)
    #expect(safeLongAscii.hasSuffix(".pdf"))

    let longCjk = String(repeating: "发", count: 120) + ".xlsx" // 360+ UTF-8 bytes
    let safeLongCjk = AttachmentCachePathSanitizer.safeFilename(longCjk, fallbackPartId: "p1")
    #expect(safeLongCjk.utf8.count <= 200)
    #expect(safeLongCjk.hasSuffix(".xlsx"))
}
