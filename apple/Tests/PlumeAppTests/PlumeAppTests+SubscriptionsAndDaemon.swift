import Darwin
import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumeClient

@Test func subscriptionModelsLaunchOptionsAndLegacyDecoding() throws {
    // 1. SmartFolder.subscriptions & --view subscriptions launch parsing
    #expect(SmartFolder.subscriptions.rawValue == "subscriptions")
    #expect(!SmartFolder.subscriptions.systemImage.isEmpty)
    let launchOpts = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp", "--view", "subscriptions", "--demo"],
        environment: [:]
    )
    #expect(launchOpts.smartFolder == .subscriptions)
    #expect(launchOpts.demoMode == true)

    // 2. SmartFolderCounts.subscriptions legacy default & explicit decode
    let legacyCountsJson = """
    {
      "unified_inbox": 4,
      "needs_reply": 1,
      "follow_up": 0,
      "snoozed": 0,
      "verification_codes": 1,
      "starred": 0,
      "scheduled": 0,
      "drafts": 0,
      "temp_mail": 0
    }
    """.data(using: .utf8)!
    let legacyCounts = try JSONDecoder().decode(SmartFolderCounts.self, from: legacyCountsJson)
    #expect(legacyCounts.subscriptions == 0)

    let withSubsCountsJson = """
    {
      "unified_inbox": 4,
      "needs_reply": 1,
      "follow_up": 0,
      "snoozed": 0,
      "verification_codes": 1,
      "starred": 0,
      "scheduled": 0,
      "drafts": 0,
      "temp_mail": 0,
      "subscriptions": 7
    }
    """.data(using: .utf8)!
    let withSubsCounts = try JSONDecoder().decode(SmartFolderCounts.self, from: withSubsCountsJson)
    #expect(withSubsCounts.subscriptions == 7)

    // 3. MessageSummary unsubscribe fields legacy default & explicit decode
    let legacySummaryJson = """
    {
      "id": "acc:INBOX:10",
      "account_id": "acc",
      "folder_path": "INBOX",
      "uid": 10,
      "thread_id": "t10",
      "subject": "Hello",
      "from": {"name": "Alice", "address": "alice@example.com"},
      "to": [],
      "date_ts": 1735276800,
      "snippet": "Hi",
      "is_read": true,
      "is_starred": false,
      "is_draft": false,
      "has_attachments": false,
      "needs_reply": false
    }
    """.data(using: .utf8)!
    let legacySummary = try JSONDecoder().decode(MessageSummary.self, from: legacySummaryJson)
    #expect(legacySummary.unsubscribeUrl == nil)
    #expect(legacySummary.unsubscribeMailto == nil)
    #expect(legacySummary.unsubscribeOneClick == false)
    #expect(legacySummary.hasUnsubscribeAction == false)

    let unsubSummaryJson = """
    {
      "id": "acc:INBOX:11",
      "account_id": "acc",
      "folder_path": "INBOX",
      "uid": 11,
      "thread_id": "t11",
      "subject": "Weekly Tech Digest",
      "from": {"name": "Tech Digest", "address": "digest@tech.example"},
      "to": [],
      "date_ts": 1735276900,
      "snippet": "Issue #42",
      "is_read": false,
      "is_starred": false,
      "is_draft": false,
      "has_attachments": false,
      "needs_reply": false,
      "category": "newsletters",
      "unsubscribe_url": "https://tech.example/unsub?token=abc",
      "unsubscribe_mailto": "mailto:unsub@tech.example",
      "unsubscribe_one_click": true
    }
    """.data(using: .utf8)!
    let unsubSummary = try JSONDecoder().decode(MessageSummary.self, from: unsubSummaryJson)
    #expect(unsubSummary.unsubscribeUrl == "https://tech.example/unsub?token=abc")
    #expect(unsubSummary.unsubscribeMailto == "mailto:unsub@tech.example")
    #expect(unsubSummary.unsubscribeOneClick == true)
    #expect(unsubSummary.hasUnsubscribeAction == true)

    // 4. SenderPreference.unsubscribedAtTs explicit-null encoding and isEmpty
    let unsubPref = SenderPreference(
        senderAddr: "digest@tech.example",
        unsubscribedAtTs: 1_735_300_000
    )
    #expect(!unsubPref.isEmpty)
    let encodedUnsubPref = try JSONEncoder().encode(unsubPref)
    let objUnsubPref = try #require(try JSONSerialization.jsonObject(with: encodedUnsubPref) as? [String: Any])
    #expect((objUnsubPref["unsubscribed_at_ts"] as? NSNumber)?.int64Value == 1_735_300_000)
    let decodedUnsubPref = try JSONDecoder().decode(SenderPreference.self, from: encodedUnsubPref)
    #expect(decodedUnsubPref.unsubscribedAtTs == 1_735_300_000)

    let clearedPref = SenderPreference(senderAddr: "digest@tech.example")
    #expect(clearedPref.isEmpty)
    let encodedCleared = try JSONEncoder().encode(clearedPref)
    let objCleared = try #require(try JSONSerialization.jsonObject(with: encodedCleared) as? [String: Any])
    #expect(objCleared["unsubscribed_at_ts"] is NSNull)

    // 5. SubscriptionSenderSummary, SubscriptionUnsubscribeResult, SubscriptionArchiveSenderResult, AiDigestSubscriptionsResult
    let senderJson = """
    {
      "sender_addr": "digest@tech.example",
      "sender_name": "Tech Digest",
      "account_id": "acc",
      "category": "newsletters",
      "total_count": 12,
      "recent_30d_count": 4,
      "unread_count": 4,
      "read_rate_pct": 0,
      "is_inactive": true,
      "latest_message_id": "acc:INBOX:11",
      "latest_subject": "Weekly Tech Digest",
      "latest_date_ts": 1735276900,
      "unsubscribe_url": "https://tech.example/unsub?token=abc",
      "unsubscribe_mailto": null,
      "unsubscribe_one_click": true,
      "unsubscribed_at_ts": null
    }
    """.data(using: .utf8)!
    let senderSummary = try JSONDecoder().decode(SubscriptionSenderSummary.self, from: senderJson)
    #expect(senderSummary.id == "digest@tech.example")
    #expect(senderSummary.senderName == "Tech Digest")
    #expect(senderSummary.recent30dCount == 4)
    #expect(senderSummary.readRatePct == 0)
    #expect(senderSummary.isInactive == true)
    #expect(senderSummary.unsubscribeOneClick == true)
    #expect(senderSummary.isUnsubscribed == false)

    let unsubResultJson = """
    {
      "status": "unsubscribed_one_click",
      "sender_addr": "digest@tech.example",
      "target_url": "https://tech.example/unsub?token=abc",
      "target_mailto": null,
      "archived_count": 4,
      "unsubscribed_at_ts": 1735300000
    }
    """.data(using: .utf8)!
    let unsubResult = try JSONDecoder().decode(SubscriptionUnsubscribeResult.self, from: unsubResultJson)
    #expect(unsubResult.status == "unsubscribed_one_click")
    #expect(unsubResult.archivedCount == 4)
    #expect(unsubResult.unsubscribedAtTs == 1_735_300_000)

    let archiveResultJson = """
    {
      "sender_addr": "digest@tech.example",
      "archived_count": 9
    }
    """.data(using: .utf8)!
    let archiveResult = try JSONDecoder().decode(SubscriptionArchiveSenderResult.self, from: archiveResultJson)
    #expect(archiveResult.senderAddr == "digest@tech.example")
    #expect(archiveResult.archivedCount == 9)

    let digestJson = """
    {
      "headline": "2 newsletters worth skimming today",
      "items": [
        {
          "message_id": "acc:INBOX:11",
          "sender_name": "Tech Digest",
          "subject": "Weekly Tech Digest",
          "takeaway": "Swift 6.1 and Rust async updates."
        }
      ],
      "generated_at_ts": 1735300100
    }
    """.data(using: .utf8)!
    let digest = try JSONDecoder().decode(AiDigestSubscriptionsResult.self, from: digestJson)
    #expect(digest.headline == "2 newsletters worth skimming today")
    #expect(digest.items.count == 1)
    #expect(digest.items[0].messageId == "acc:INBOX:11")
    #expect(digest.generatedAtTs == 1_735_300_100)

    // 6. SubscriptionFilter localization
    for locale in AppLanguage.supportedLocaleCodes {
        for filter in SubscriptionFilter.allCases {
            let title = filter.localizedTitle(localeCode: locale)
            #expect(!title.hasPrefix("subscriptions.filter."), "Unresolved filter \(filter) for \(locale)")
            #expect(!title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }
}

@Test func plumeApiClientUnixSocketRoundTripsSubscriptionsContract() async throws {
    let sockPath = "/tmp/plume-subs-\(UUID().uuidString.prefix(8)).sock"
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
    #expect(Darwin.listen(listenFd, 8) == 0)

    final class Box: @unchecked Sendable {
        var requests: [[String: Any]] = []
    }
    let box = Box()

    let serverTask = startDedicatedThread {
        for _ in 0..<4 {
            let conn = Darwin.accept(listenFd, nil, nil)
            if conn < 0 { break }
            defer { Darwin.close(conn) }

            var raw = Data()
            var chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = Darwin.read(conn, &chunk, chunk.count)
                if n <= 0 { break }
                raw.append(contentsOf: chunk[0..<n])
                if raw.contains(0x0A) { break }
            }
            guard let lineData = (raw.split(separator: 0x0A) as [Data]).first.map(Data.init),
                  let reqObj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let id = reqObj["id"] as? String,
                  let method = reqObj["method"] as? String else {
                continue
            }
            let params = reqObj["params"] as? [String: Any] ?? [:]
            box.requests.append(reqObj)

            let resultObj: Any
            switch method {
            case "subscriptions.list":
                resultObj = [
                    [
                        "sender_addr": "digest@tech.example",
                        "sender_name": "Tech Digest",
                        "account_id": "acc",
                        "category": "newsletters",
                        "total_count": 8,
                        "recent_30d_count": 4,
                        "unread_count": 4,
                        "read_rate_pct": 0,
                        "is_inactive": true,
                        "latest_message_id": "acc:INBOX:11",
                        "latest_subject": "Weekly Tech Digest",
                        "latest_date_ts": 1_735_276_900,
                        "unsubscribe_url": "https://tech.example/unsub",
                        "unsubscribe_mailto": NSNull(),
                        "unsubscribe_one_click": true,
                        "unsubscribed_at_ts": NSNull(),
                    ]
                ]
            case "subscriptions.unsubscribe":
                let sender = params["sender_addr"] as? String ?? ""
                let archive = params["archive_existing"] as? Bool ?? false
                resultObj = [
                    "status": "unsubscribed_one_click",
                    "sender_addr": sender,
                    "target_url": "https://tech.example/unsub",
                    "target_mailto": NSNull(),
                    "archived_count": archive ? 4 : 0,
                    "unsubscribed_at_ts": 1_735_300_000,
                ]
            case "subscriptions.archive_sender":
                let sender = params["sender_addr"] as? String ?? ""
                resultObj = [
                    "sender_addr": sender,
                    "archived_count": 6,
                ]
            case "ai.digest_subscriptions":
                resultObj = [
                    "headline": "Top newsletter highlights",
                    "items": [
                        [
                            "message_id": "acc:INBOX:11",
                            "sender_name": "Tech Digest",
                            "subject": "Weekly Tech Digest",
                            "takeaway": "Key platform updates.",
                        ]
                    ],
                    "generated_at_ts": 1_735_300_123,
                ]
            default:
                resultObj = [:]
            }

            let respObj: [String: Any] = ["id": id, "result": resultObj]
            if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
                respData.append(0x0A)
                _ = respData.withUnsafeBytes { ptr in
                    Darwin.write(conn, ptr.baseAddress, respData.count)
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))

    let subs = try await client.listSubscriptions()
    #expect(subs.count == 1)
    #expect(subs[0].senderAddr == "digest@tech.example")
    #expect(subs[0].unsubscribeOneClick == true)

    let unsub = try await client.unsubscribeSender(
        senderAddr: "digest@tech.example",
        messageId: "acc:INBOX:11",
        archiveExisting: true
    )
    #expect(unsub.status == "unsubscribed_one_click")
    #expect(unsub.archivedCount == 4)

    let archived = try await client.archiveSubscriptionSender(senderAddr: "digest@tech.example")
    #expect(archived.senderAddr == "digest@tech.example")
    #expect(archived.archivedCount == 6)

    let digest = try await client.aiDigestSubscriptions(outputLanguage: "zh-CN")
    #expect(digest.headline == "Top newsletter highlights")
    #expect(digest.items.count == 1)
    #expect(digest.items[0].messageId == "acc:INBOX:11")

    await serverTask.value
    #expect(box.requests.map { $0["method"] as? String } == [
        "subscriptions.list",
        "subscriptions.unsubscribe",
        "subscriptions.archive_sender",
        "ai.digest_subscriptions",
    ])
    let unsubParams = box.requests[1]["params"] as? [String: Any]
    #expect(unsubParams?["sender_addr"] as? String == "digest@tech.example")
    #expect(unsubParams?["message_id"] as? String == "acc:INBOX:11")
    #expect(unsubParams?["archive_existing"] as? Bool == true)
    let archiveParams = box.requests[2]["params"] as? [String: Any]
    #expect(archiveParams?["sender_addr"] as? String == "digest@tech.example")
    let digestParams = box.requests[3]["params"] as? [String: Any]
    #expect(digestParams?["output_language"] as? String == "zh-CN")
}

@Test func detailBannerAndSettingsUnsubscribeLocalizationAndSenderPreferenceState() {
    // 1. Localization keys reused across Reading Pane quick unsubscribe & Settings Remembered Senders badge
    #expect(L10n.string("subscriptions.action.unsubscribe", localeCode: "en") == "Unsubscribe")
    #expect(L10n.string("subscriptions.action.unsubscribe", localeCode: "zh-Hans") == "退订")
    #expect(L10n.string("subscriptions.badge.unsubscribed", localeCode: "en") == "Unsubscribed")
    #expect(L10n.string("subscriptions.badge.unsubscribed", localeCode: "zh-Hans") == "已退订")

    // 2. SenderPreference.unsubscribedAtTs active vs cleared isEmpty transitions
    var pref = SenderPreference(senderAddr: "News@Example.COM")
    #expect(pref.isEmpty == true)
    #expect(SenderPreference.normalizedAddress("  News@Example.COM \n") == "news@example.com")

    pref.unsubscribedAtTs = 1_735_300_500
    #expect(pref.isEmpty == false)

    pref.unsubscribedAtTs = nil
    #expect(pref.isEmpty == true)

    // Preserves non-empty state when another rule remains active alongside cleared unsubscribedAtTs
    pref.defaultCategory = .promotions
    pref.unsubscribedAtTs = 1_735_300_500
    #expect(pref.isEmpty == false)
    pref.unsubscribedAtTs = nil
    #expect(pref.isEmpty == false)
    pref.defaultCategory = nil
    #expect(pref.isEmpty == true)
}

@Test func subscriptionUnsubscribeResultValidationRejectsUnsafeUrlsAndMailto() {
    let mkUrl = { (raw: String?) in
        SubscriptionUnsubscribeResult(
            status: "open_url",
            senderAddr: "news@example.com",
            targetUrl: raw,
            targetMailto: nil,
            archivedCount: 0,
            unsubscribedAtTs: 1_735_300_000
        )
    }

    // Rejected schemes, credentials, and local hosts
    for bad in [
        "file:///etc/passwd",
        "javascript:alert(1)",
        "http://example.com/unsub",
        "https://user:pass@example.com/unsub",
        "https://user@example.com/unsub",
        "https://localhost/unsub",
        "https://sub.localhost/unsub",
        "https://printer.local/unsub",
        "https:///missing-host",
        "",
    ] {
        #expect(mkUrl(bad).validatedHttpsOpenUrl() == nil, "expected \(bad) to be rejected")
    }
    #expect(mkUrl(nil).validatedHttpsOpenUrl() == nil)

    // Accepted valid HTTPS URL
    let goodUrl = mkUrl("https://news.example.com/unsub?token=abc").validatedHttpsOpenUrl()
    #expect(goodUrl?.absoluteString == "https://news.example.com/unsub?token=abc")

    let mkMailto = { (raw: String?) in
        SubscriptionUnsubscribeResult(
            status: "open_mailto",
            senderAddr: "news@example.com",
            targetUrl: nil,
            targetMailto: raw,
            archivedCount: 0,
            unsubscribedAtTs: 1_735_300_000
        )
    }

    // Rejected multi-recipient, CRLF, whitespace, and malformed mailto
    for badMailto in [
        "mailto:a@b.com,c@d.com",
        "mailto:a@b.com;c@d.com",
        "mailto:unsub@news.example.com\r\nBcc:evil@attacker.test",
        "mailto:unsub@news.example.com?subject=ok\r\nBcc:evil@attacker.test",
        "mailto:has space@news.example.com",
        "mailto:not-an-email",
        "mailto:",
        "",
    ] {
        #expect(mkMailto(badMailto).validatedMailtoRecipient() == nil, "expected \(badMailto) to be rejected")
    }
    #expect(mkMailto(nil).validatedMailtoRecipient() == nil)

    // Accepted valid and percent-encoded single mailto
    #expect(
        mkMailto("mailto:unsub@news.example.com?subject=unsubscribe").validatedMailtoRecipient()
            == "unsub@news.example.com"
    )
    #expect(
        mkMailto("mailto:unsub%40news.example.com?subject=bye").validatedMailtoRecipient()
            == "unsub@news.example.com"
    )
}

@Test func localDaemonSocketPrepareRemovesStaleDeadSocketAndReturnsFalse() async throws {
    let sockPath = "/tmp/plume-stale-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    // Create a real dead Unix socket file on disk (bound, then closed -> ECONNREFUSED / errno 61).
    let deadFd = try bindUnixSocketForTest(at: sockPath)
    Darwin.close(deadFd)
    #expect(FileManager.default.fileExists(atPath: sockPath))

    let alreadyRunning = await LocalDaemonSocketHelper.prepareSocketForLaunch(socketPath: sockPath)
    #expect(alreadyRunning == false)
    #expect(FileManager.default.fileExists(atPath: sockPath) == false)
}

@Test func localDaemonSocketPrepareKeepsLiveSocketAndReturnsTrue() async throws {
    let sockPath = "/tmp/plume-live-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let listenFd = try bindUnixSocketForTest(at: sockPath)
    defer { Darwin.close(listenFd) }
    #expect(Darwin.listen(listenFd, 4) == 0)

    let serverTask = startDedicatedThread {
        serveSingleStatusRpc(listenFd: listenFd)
    }

    let alreadyRunning = await LocalDaemonSocketHelper.prepareSocketForLaunch(socketPath: sockPath)
    await serverTask.value

    #expect(alreadyRunning == true)
    #expect(FileManager.default.fileExists(atPath: sockPath) == true)
}

@Test func localDaemonSocketWaitDoesNotReturnEarlyOnStaleSocketAndSucceedsOnceReady() async throws {
    let sockPath = "/tmp/plume-wait-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    // Pre-populate a stale dead socket file (simulates DaemonLauncher racing a stale socket on disk).
    let deadFd = try bindUnixSocketForTest(at: sockPath)
    Darwin.close(deadFd)
    #expect(FileManager.default.fileExists(atPath: sockPath))

    let startedAt = Date()
    let serverTask = startDedicatedThread {
        Thread.sleep(forTimeInterval: 0.08)
        guard let listenFd = try? bindUnixSocketForTest(at: sockPath) else { return }
        defer { Darwin.close(listenFd) }
        guard Darwin.listen(listenFd, 4) == 0 else { return }
        serveSingleStatusRpc(listenFd: listenFd, timeoutMs: 15_000)
    }

    let ready = await LocalDaemonSocketHelper.waitUntilDaemonReady(
        socketPath: sockPath,
        timeoutSeconds: 15.0,
        pollIntervalMilliseconds: 15
    )
    let elapsed = Date().timeIntervalSince(startedAt)
    await serverTask.value

    #expect(ready == true)
    #expect(elapsed >= 0.05, "waitUntilDaemonReady must wait for live status RPC instead of returning early on stale fileExists")
}

@Test func localDaemonSocketWaitExitsPromptlyWhenProcessTerminates() async throws {
    let sockPath = "/tmp/plume-exit-\(UUID().uuidString.prefix(8)).sock"
    defer { unlink(sockPath) }

    let startedAt = Date()
    let ready = await LocalDaemonSocketHelper.waitUntilDaemonReady(
        socketPath: sockPath,
        timeoutSeconds: 5.0,
        pollIntervalMilliseconds: 50,
        isProcessRunning: { false }
    )
    let elapsed = Date().timeIntervalSince(startedAt)

    #expect(ready == false)
    #expect(elapsed < 1.0, "waitUntilDaemonReady should abort early if the daemon process exited")
}
