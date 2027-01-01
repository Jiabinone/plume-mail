import Darwin
import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumeClient

// MARK: - SavedSearch Model Tests

@Test func savedSearchDecodesSnakeCaseAndDefensiveDefaults() throws {
    let fullJson = """
    {
      "id": "ss-1",
      "name": "VIP 未读",
      "query": "is:vip is:unread",
      "icon": "crown.fill",
      "color": "amber",
      "position": 2,
      "created_at_ts": 1735276800,
      "updated_at_ts": 1735277000
    }
    """.data(using: .utf8)!
    let decoded = try JSONDecoder().decode(SavedSearch.self, from: fullJson)
    #expect(decoded.id == "ss-1")
    #expect(decoded.name == "VIP 未读")
    #expect(decoded.query == "is:vip is:unread")
    #expect(decoded.icon == "crown.fill")
    #expect(decoded.color == "amber")
    #expect(decoded.position == 2)
    #expect(decoded.createdAtTs == 1_735_276_800)
    #expect(decoded.updatedAtTs == 1_735_277_000)

    let encoded = try JSONEncoder().encode(decoded)
    let rawObj = try JSONSerialization.jsonObject(with: encoded)
    let obj = try #require(rawObj as? [String: Any])
    #expect(obj["created_at_ts"] as? Int64 == 1_735_276_800)
    #expect(obj["updated_at_ts"] as? Int64 == 1_735_277_000)

    let minimalJson = """
    {
      "id": "ss-2",
      "name": "Invoices",
      "query": "has:attachment category:updates"
    }
    """.data(using: .utf8)!
    let minimal = try JSONDecoder().decode(SavedSearch.self, from: minimalJson)
    #expect(minimal.icon == "bookmark.fill")
    #expect(minimal.color == "indigo")
    #expect(minimal.position == 0)
    #expect(minimal.createdAtTs == 0)
    #expect(minimal.updatedAtTs == 0)

    #expect(SavedSearch.presetIcons == [
        "bookmark.fill", "star.fill", "crown.fill", "doc.text.fill",
        "paperclip", "tag.fill", "bell.fill", "bolt.fill",
    ])
    #expect(SavedSearch.presetColors == ["indigo", "blue", "teal", "purple", "amber", "green"])
}

// MARK: - ReplyTemplate Model Tests

@Test func replyTemplateDecodesSnakeCaseAndDefensiveDefaults() throws {
    let fullJson = """
    {
      "id": "tpl-1",
      "title": "收到并确认",
      "shortcut": "ack",
      "body": "{{sender_name}} 你好，邮件已收到。",
      "usage_count": 7,
      "created_at_ts": 1735276800,
      "updated_at_ts": 1735277200
    }
    """.data(using: .utf8)!
    let decoded = try JSONDecoder().decode(ReplyTemplate.self, from: fullJson)
    #expect(decoded.id == "tpl-1")
    #expect(decoded.title == "收到并确认")
    #expect(decoded.shortcut == "ack")
    #expect(decoded.body == "{{sender_name}} 你好，邮件已收到。")
    #expect(decoded.usageCount == 7)
    #expect(decoded.createdAtTs == 1_735_276_800)
    #expect(decoded.updatedAtTs == 1_735_277_200)

    let encoded = try JSONEncoder().encode(decoded)
    let rawObj = try JSONSerialization.jsonObject(with: encoded)
    let obj = try #require(rawObj as? [String: Any])
    #expect(obj["usage_count"] as? UInt64 == 7)
    #expect(obj["created_at_ts"] as? Int64 == 1_735_276_800)
    #expect(obj["updated_at_ts"] as? Int64 == 1_735_277_200)

    let minimalJson = """
    {
      "id": "tpl-2",
      "title": "Quick note",
      "body": "Thanks!"
    }
    """.data(using: .utf8)!
    let minimal = try JSONDecoder().decode(ReplyTemplate.self, from: minimalJson)
    #expect(minimal.shortcut == "")
    #expect(minimal.usageCount == 0)
    #expect(minimal.createdAtTs == 0)
    #expect(minimal.updatedAtTs == 0)
}

// MARK: - SenderProfile Model Tests

@Test func senderProfileDecodesSnakeCaseAndDefensiveDefaults() throws {
    let fullJson = """
    {
      "sender_addr": "lin@acme.dev",
      "sender_name": "林知遥",
      "total_messages": 14,
      "unread_messages": 2,
      "attachment_count": 5,
      "first_seen_ts": 1730000000,
      "last_seen_ts": 1735276800,
      "is_vip": true,
      "is_trusted_remote": true,
      "preference": {
        "sender_addr": "lin@acme.dev",
        "is_vip": true,
        "default_category": "primary",
        "updated_at_ts": 1735276800
      },
      "recent_messages": [
        {
          "id": "work:INBOX:201",
          "account_id": "work",
          "folder_path": "INBOX",
          "uid": 201,
          "thread_id": "t-201",
          "subject": "视觉定稿评审",
          "from": {"name": "林知遥", "address": "lin@acme.dev"},
          "to": [{"name": "我", "address": "me@acme.dev"}],
          "date_ts": 1735276800,
          "snippet": "请查收最新 PDF",
          "is_read": false,
          "is_starred": true,
          "is_draft": false,
          "has_attachments": true,
          "needs_reply": true
        }
      ]
    }
    """.data(using: .utf8)!
    let profile = try JSONDecoder().decode(SenderProfile.self, from: fullJson)
    #expect(profile.senderAddr == "lin@acme.dev")
    #expect(profile.senderName == "林知遥")
    #expect(profile.totalMessages == 14)
    #expect(profile.unreadMessages == 2)
    #expect(profile.attachmentCount == 5)
    #expect(profile.firstSeenTs == 1_730_000_000)
    #expect(profile.lastSeenTs == 1_735_276_800)
    #expect(profile.isVip == true)
    #expect(profile.isTrustedRemote == true)
    #expect(profile.preference?.senderAddr == "lin@acme.dev")
    #expect(profile.preference?.isVip == true)
    #expect(profile.recentMessages.count == 1)
    #expect(profile.recentMessages[0].id == "work:INBOX:201")

    let minimalJson = """
    {
      "sender_addr": "new@example.com"
    }
    """.data(using: .utf8)!
    let minimal = try JSONDecoder().decode(SenderProfile.self, from: minimalJson)
    #expect(minimal.senderAddr == "new@example.com")
    #expect(minimal.senderName == nil)
    #expect(minimal.totalMessages == 0)
    #expect(minimal.unreadMessages == 0)
    #expect(minimal.attachmentCount == 0)
    #expect(minimal.firstSeenTs == nil)
    #expect(minimal.lastSeenTs == nil)
    #expect(minimal.isVip == false)
    #expect(minimal.isTrustedRemote == false)
    #expect(minimal.preference == nil)
    #expect(minimal.recentMessages.isEmpty)
}

// MARK: - ReplyTemplateRenderer Tests

@Test func replyTemplateRendererSubstitutesPlaceholdersAndStripsSubjectPrefixes() throws {
    var comps = DateComponents()
    comps.year = 2026
    comps.month = 4
    comps.day = 15
    comps.hour = 12
    let fixedDate = try #require(Calendar.current.date(from: comps))

    let ctx = ReplyTemplateRenderer.Context(
        senderName: "Alice Lin",
        senderEmail: "alice@acme.dev",
        subject: "Re: Fwd: 回复：Q3 Roadmap",
        myName: "Bob",
        date: fixedDate
    )
    let body = "Hi {{sender_name}} ({{sender_email}}),\nRegarding {{subject}} on {{date}}.\nBest,\n{{my_name}}"
    let rendered = ReplyTemplateRenderer.render(body: body, context: ctx)
    #expect(rendered == "Hi Alice Lin (alice@acme.dev),\nRegarding Q3 Roadmap on 2026-04-15.\nBest,\nBob")

    // Falls back to email local part when senderName is nil or blank
    let fallbackCtx = ReplyTemplateRenderer.Context(
        senderName: "   ",
        senderEmail: "carol.chen@example.com",
        subject: "转发: Re: Budget Review",
        myName: nil,
        date: fixedDate
    )
    let fallbackRendered = ReplyTemplateRenderer.render(
        body: "{{sender_name}} / {{subject}} / {{my_name}}",
        context: fallbackCtx
    )
    #expect(fallbackRendered == "carol.chen / Budget Review / ")

    // Empty senderName and nil senderEmail -> empty string
    let emptyCtx = ReplyTemplateRenderer.Context(date: fixedDate)
    #expect(ReplyTemplateRenderer.render(body: "[{{sender_name}}]", context: emptyCtx) == "[]")
}

@Test func replyTemplateRendererNormalizesShortcutsAndExpandsTrailingSlash() {
    #expect(ReplyTemplateRenderer.normalizeShortcut("  /ACK  ") == "ack")
    #expect(ReplyTemplateRenderer.normalizeShortcut("///Meet_2026-a!") == "meet_2026-a")
    #expect(ReplyTemplateRenderer.normalizeShortcut("   ") == "")

    // Valid trailing slash tokens
    let startToken = ReplyTemplateRenderer.trailingSlashToken(in: "/ack")
    #expect(startToken?.token == "ack")
    #expect(startToken.map { String("/ack"[$0.range]) } == "/ack")

    let afterSpace = ReplyTemplateRenderer.trailingSlashToken(in: "Hi there /MEET")
    #expect(afterSpace?.token == "meet")
    #expect(afterSpace.map { String("Hi there /MEET"[$0.range]) } == "/MEET")

    let afterNewline = ReplyTemplateRenderer.trailingSlashToken(in: "Line 1\n/thx_1")
    #expect(afterNewline?.token == "thx_1")

    // Non-matching cases
    #expect(ReplyTemplateRenderer.trailingSlashToken(in: "/") == nil)
    #expect(ReplyTemplateRenderer.trailingSlashToken(in: "/ack ") == nil)
    #expect(ReplyTemplateRenderer.trailingSlashToken(in: "https://example.com/ack") == nil)
    #expect(ReplyTemplateRenderer.trailingSlashToken(in: "foo/bar") == nil)
    #expect(ReplyTemplateRenderer.trailingSlashToken(in: "plain text") == nil)

    let templates = [
        ReplyTemplate(id: "t1", title: "Ack", shortcut: "ack", body: "Got it, {{sender_name}}!"),
        ReplyTemplate(id: "t2", title: "Meet", shortcut: "/meet", body: "Let's meet about {{subject}}."),
    ]
    let ctx = ReplyTemplateRenderer.Context(
        senderName: "Lin",
        senderEmail: "lin@acme.dev",
        subject: "Re: Launch",
        myName: "Alex"
    )

    let expanded = ReplyTemplateRenderer.expandTrailingSlash(
        in: "Quick note:\n/ack",
        templates: templates,
        context: ctx
    )
    #expect(expanded?.matchedTemplate.id == "t1")
    #expect(expanded?.expanded == "Quick note:\nGot it, Lin!")

    let expandedWithSlashInTemplate = ReplyTemplateRenderer.expandTrailingSlash(
        in: "/MEET",
        templates: templates,
        context: ctx
    )
    #expect(expandedWithSlashInTemplate?.matchedTemplate.id == "t2")
    #expect(expandedWithSlashInTemplate?.expanded == "Let's meet about Launch.")

    #expect(ReplyTemplateRenderer.expandTrailingSlash(in: "/unknown", templates: templates, context: ctx) == nil)
}

// MARK: - ThreadTimelineHelper Tests

@Test func threadTimelineHelperOrdersNavigatesAndComputesPositions() {
    func makeMsg(id: String, dateTs: Int64) -> MessageSummary {
        MessageSummary(
            id: id,
            accountId: "work",
            folderPath: "INBOX",
            uid: 1,
            threadId: "t1",
            subject: "Thread",
            from: EmailAddress(name: "A", address: "a@example.com"),
            to: [],
            dateTs: dateTs,
            snippet: "",
            isRead: true,
            isStarred: false,
            isDraft: false,
            hasAttachments: false,
            needsReply: false
        )
    }

    let m3 = makeMsg(id: "m3", dateTs: 300)
    let m1b = makeMsg(id: "m1b", dateTs: 100)
    let m1a = makeMsg(id: "m1a", dateTs: 100)
    let m2 = makeMsg(id: "m2", dateTs: 200)
    let unsorted = [m3, m1b, m2, m1a]

    let ordered = ThreadTimelineHelper.orderedChronologically(unsorted)
    #expect(ordered.map(\.id) == ["m1a", "m1b", "m2", "m3"])

    // Adjacent navigation without wrapping
    #expect(ThreadTimelineHelper.adjacentMessageId(in: unsorted, currentId: "m1a", delta: -1) == nil)
    #expect(ThreadTimelineHelper.adjacentMessageId(in: unsorted, currentId: "m1a", delta: 1) == "m1b")
    #expect(ThreadTimelineHelper.adjacentMessageId(in: unsorted, currentId: "m2", delta: -1) == "m1b")
    #expect(ThreadTimelineHelper.adjacentMessageId(in: unsorted, currentId: "m2", delta: 1) == "m3")
    #expect(ThreadTimelineHelper.adjacentMessageId(in: unsorted, currentId: "m3", delta: 1) == nil)
    #expect(ThreadTimelineHelper.adjacentMessageId(in: unsorted, currentId: "missing", delta: 1) == nil)

    // Position labels (1-based)
    let firstPos = ThreadTimelineHelper.positionLabel(in: unsorted, currentId: "m1a")
    #expect(firstPos?.current == 1)
    #expect(firstPos?.total == 4)

    let lastPos = ThreadTimelineHelper.positionLabel(in: unsorted, currentId: "m3")
    #expect(lastPos?.current == 4)
    #expect(lastPos?.total == 4)

    #expect(ThreadTimelineHelper.positionLabel(in: unsorted, currentId: "missing") == nil)
}

// MARK: - PlumeAPIClient Unix-Socket Contract Test

@Test func plumeApiClientUnixSocketRoundTripsProductivityContracts() async throws {
    let sockPath = "/tmp/plume-prod-\(UUID().uuidString.prefix(8)).sock"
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
    #expect(Darwin.listen(listenFd, 16) == 0)

    final class CaptureBox: @unchecked Sendable {
        private let lock = NSLock()
        private var requests: [(method: String, params: [String: Any])] = []
        private var finished = false
        private var completion: (() -> Void)?

        func record(method: String, params: [String: Any]) {
            lock.lock()
            requests.append((method: method, params: params))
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
        for _ in 0..<8 {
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

            let resultObj: Any
            switch method {
            case "saved_searches.list":
                resultObj = [
                    [
                        "id": "ss-1",
                        "name": "VIP 未读",
                        "query": "is:vip is:unread",
                        "icon": "crown.fill",
                        "color": "amber",
                        "position": 0,
                        "created_at_ts": 1_735_276_800,
                        "updated_at_ts": 1_735_276_800,
                    ],
                ]
            case "saved_searches.upsert":
                let input = params["saved_search"] as? [String: Any] ?? [:]
                resultObj = [
                    "id": "ss-new",
                    "name": input["name"] as? String ?? "",
                    "query": input["query"] as? String ?? "",
                    "icon": input["icon"] as? String ?? "bookmark.fill",
                    "color": input["color"] as? String ?? "indigo",
                    "position": input["position"] as? Int ?? 1,
                    "created_at_ts": 1_735_276_900,
                    "updated_at_ts": 1_735_276_900,
                ]
            case "saved_searches.delete":
                resultObj = ["deleted": true]
            case "templates.list":
                resultObj = [
                    [
                        "id": "tpl-1",
                        "title": "收到并确认",
                        "shortcut": "ack",
                        "body": "{{sender_name}} 你好，已收到。",
                        "usage_count": 3,
                        "created_at_ts": 1_735_276_800,
                        "updated_at_ts": 1_735_276_800,
                    ],
                ]
            case "templates.upsert":
                let input = params["template"] as? [String: Any] ?? [:]
                resultObj = [
                    "id": "tpl-new",
                    "title": input["title"] as? String ?? "",
                    "shortcut": input["shortcut"] as? String ?? "",
                    "body": input["body"] as? String ?? "",
                    "usage_count": 0,
                    "created_at_ts": 1_735_276_900,
                    "updated_at_ts": 1_735_276_900,
                ]
            case "templates.delete":
                resultObj = ["deleted": true]
            case "templates.record_use":
                resultObj = [
                    "id": params["id"] as? String ?? "tpl-1",
                    "title": "收到并确认",
                    "shortcut": "ack",
                    "body": "{{sender_name}} 你好，已收到。",
                    "usage_count": 4,
                    "created_at_ts": 1_735_276_800,
                    "updated_at_ts": 1_735_277_000,
                ]
            case "senders.profile":
                resultObj = [
                    "sender_addr": params["sender_addr"] as? String ?? "",
                    "sender_name": "林知遥",
                    "total_messages": 12,
                    "unread_messages": 1,
                    "attachment_count": 4,
                    "first_seen_ts": 1_730_000_000,
                    "last_seen_ts": 1_735_276_800,
                    "is_vip": true,
                    "is_trusted_remote": false,
                    "recent_messages": [],
                ]
            default:
                resultObj = [:]
            }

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

    let savedList = try await client.listSavedSearches()
    let upsertedSaved = try await client.upsertSavedSearch(
        SavedSearch(name: "Bills", query: "has:attachment", icon: "doc.text.fill", color: "teal", position: 1)
    )
    let deletedSaved = try await client.deleteSavedSearch(id: "ss-new")

    let tplList = try await client.listReplyTemplates()
    let upsertedTpl = try await client.upsertReplyTemplate(
        ReplyTemplate(title: "Thanks", shortcut: "thx", body: "Thanks {{sender_name}}!")
    )
    let deletedTpl = try await client.deleteReplyTemplate(id: "tpl-new")
    let usedTpl = try await client.recordReplyTemplateUse(id: "tpl-1")

    let profile = try await client.getSenderProfile(senderAddr: "lin@acme.dev", recentLimit: 3)

    await box.waitFinished()

    #expect(savedList.count == 1)
    #expect(savedList[0].id == "ss-1")
    #expect(upsertedSaved.id == "ss-new")
    #expect(upsertedSaved.name == "Bills")
    #expect(deletedSaved == true)

    #expect(tplList.count == 1)
    #expect(tplList[0].shortcut == "ack")
    #expect(upsertedTpl.id == "tpl-new")
    #expect(upsertedTpl.title == "Thanks")
    #expect(deletedTpl == true)
    #expect(usedTpl.usageCount == 4)

    #expect(profile.senderAddr == "lin@acme.dev")
    #expect(profile.senderName == "林知遥")
    #expect(profile.totalMessages == 12)
    #expect(profile.isVip == true)

    let reqs = box.snapshotRequests()
    #expect(reqs.count == 8)
    #expect(reqs[0].method == "saved_searches.list")
    #expect(reqs[1].method == "saved_searches.upsert")
    #expect((reqs[1].params["saved_search"] as? [String: Any])?["name"] as? String == "Bills")
    #expect(reqs[2].method == "saved_searches.delete")
    #expect(reqs[2].params["id"] as? String == "ss-new")
    #expect(reqs[3].method == "templates.list")
    #expect(reqs[4].method == "templates.upsert")
    #expect((reqs[4].params["template"] as? [String: Any])?["shortcut"] as? String == "thx")
    #expect(reqs[5].method == "templates.delete")
    #expect(reqs[5].params["id"] as? String == "tpl-new")
    #expect(reqs[6].method == "templates.record_use")
    #expect(reqs[6].params["id"] as? String == "tpl-1")
    #expect(reqs[7].method == "senders.profile")
    #expect(reqs[7].params["sender_addr"] as? String == "lin@acme.dev")
    #expect(reqs[7].params["recent_limit"] as? Int == 3)
}

@Test func replyTemplateRendererHandlesSignaturesAndQuotedRepliesSafely() {
    let tpl = ReplyTemplate(
        id: "t-ack",
        title: "收到并确认",
        shortcut: "ack",
        body: "{{sender_name}} 你好，已收到确认！"
    )
    let ctx = ReplyTemplateRenderer.Context(
        senderName: "林知遥",
        senderEmail: "zhiyao.lin@studio.example.com",
        subject: "Re: 视觉评审",
        myName: "Jiabin"
    )

    // 1. Typing /ack above a signature + quoted reply matches and expands ONLY the /ack token
    let signedReply = "/ack\n\n-- \nBest,\nJiabin\n\nOn Dec 30, 2026 wrote:\n> https://example.com/path"
    let expansion = ReplyTemplateRenderer.expandTrailingSlash(in: signedReply, templates: [tpl], context: ctx)
    #expect(expansion?.matchedTemplate.id == "t-ack")
    #expect(expansion?.expanded.hasPrefix("林知遥 你好，已收到确认！\n\n-- \nBest,\nJiabin") == true)
    #expect(expansion?.expanded.contains("https://example.com/path") == true)

    // 2. 1-click template insertion places content ABOVE signature & quoted reply, never at bottom
    let emptySignedReply = "\n\n-- \nBest,\nJiabin\n\nOn Dec 30 wrote:\n> Hello"
    let inserted = ReplyTemplateRenderer.insertRendered("林知遥 你好，已收到确认！", into: emptySignedReply)
    #expect(inserted.hasPrefix("林知遥 你好，已收到确认！\n\n-- \nBest,\nJiabin"))
}
