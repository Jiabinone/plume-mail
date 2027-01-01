import Darwin
import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumeClient

@Test func mailRuleModelsCodableWireRoundTripAndLaunchOptions() throws {
    let rawJson = """
    {
      "id": "rule-stripe-1",
      "name": "Star Stripe Invoices",
      "enabled": true,
      "account_id": "work",
      "match_mode": "all",
      "conditions": [
        { "field": "from_domain", "op": "equals", "value": "stripe.com" },
        { "field": "subject", "op": "contains", "value": "Invoice" },
        { "field": "has_attachment", "op": "is", "value": "true" }
      ],
      "actions": [
        { "kind": "star", "value": null },
        { "kind": "set_category", "value": "primary" },
        { "kind": "mark_needs_reply", "value": "true" }
      ],
      "stop_processing": true,
      "priority": 10,
      "hit_count": 7,
      "last_hit_ts": 1735276800,
      "created_at_ts": 1735000000,
      "updated_at_ts": 1735276800
    }
    """.data(using: .utf8)!

    let decoded = try JSONDecoder().decode(MailRule.self, from: rawJson)
    #expect(decoded.id == "rule-stripe-1")
    #expect(decoded.name == "Star Stripe Invoices")
    #expect(decoded.enabled == true)
    #expect(decoded.accountId == "work")
    #expect(decoded.matchMode == .all)
    #expect(decoded.conditions.count == 3)
    #expect(decoded.conditions[0].field == .fromDomain)
    #expect(decoded.conditions[0].op == .equals)
    #expect(decoded.conditions[0].value == "stripe.com")
    #expect(decoded.actions.count == 3)
    #expect(decoded.actions[0].kind == .star)
    #expect(decoded.actions[1].kind == .setCategory)
    #expect(decoded.actions[1].value == "primary")
    #expect(decoded.stopProcessing == true)
    #expect(decoded.priority == 10)
    #expect(decoded.hitCount == 7)
    #expect(decoded.lastHitTs == 1_735_276_800)

    // Re-encode and verify client UUIDs are not serialized into wire JSON
    let encodedData = try JSONEncoder().encode(decoded)
    let encodedObj = try #require(try JSONSerialization.jsonObject(with: encodedData) as? [String: Any])
    let encodedConds = try #require(encodedObj["conditions"] as? [[String: Any]])
    let encodedActs = try #require(encodedObj["actions"] as? [[String: Any]])
    #expect(encodedConds[0]["id"] == nil)
    #expect(encodedConds[0]["field"] as? String == "from_domain")
    #expect(encodedActs[0]["id"] == nil)
    #expect(encodedActs[1]["kind"] as? String == "set_category")

    let roundTripped = try JSONDecoder().decode(MailRule.self, from: encodedData)
    #expect(roundTripped == decoded)

    // RuleRunResult decodes cleanly with minimal fields using safe defaults
    let minimalRunJson = #"{"matched_count": 2}"#.data(using: .utf8)!
    let minimalRun = try JSONDecoder().decode(RuleRunResult.self, from: minimalRunJson)
    #expect(minimalRun.matchedCount == 2)
    #expect(minimalRun.affectedMessageIds.isEmpty)
    #expect(minimalRun.affectedAccountIds.isEmpty)
    #expect(minimalRun.affectedMessages.isEmpty)

    // Full AiParseRuleResult decode
    let aiParseJson = """
    {
      "rule": {
        "id": "draft-1",
        "name": "Archive CI",
        "enabled": true,
        "account_id": null,
        "match_mode": "any",
        "conditions": [
          { "field": "subject", "op": "not_contains", "value": "urgent" }
        ],
        "actions": [
          { "kind": "archive" },
          { "kind": "mark_read" }
        ]
      },
      "explanation": "Archives non-urgent messages and marks them read.",
      "preview": {
        "matched_count": 1,
        "samples": []
      }
    }
    """.data(using: .utf8)!
    let parsed = try JSONDecoder().decode(AiParseRuleResult.self, from: aiParseJson)
    #expect(parsed.rule.matchMode == .any)
    #expect(parsed.rule.stopProcessing == false)
    #expect(parsed.rule.hitCount == 0)
    #expect(parsed.explanation.contains("Archives"))
    #expect(parsed.preview.matchedCount == 1)

    // Launch options --open-settings rules & env var
    let optsArg = PlumeLaunchOptions.parse(arguments: ["PlumeApp", "--open-settings", "rules"], environment: [:])
    #expect(optsArg.openSettingsTab == "rules")
    let optsEnv = PlumeLaunchOptions.parse(arguments: ["PlumeApp"], environment: ["PLUME_OPEN_SETTINGS": "RULES"])
    #expect(optsEnv.openSettingsTab == "rules")
}

@Test func mailRuleHelperDraftsValidationSummariesAndTemplates() {
    // 1. Custom domain -> targets from_domain
    let stripeDraft = MailRuleHelper.draftForSender(
        address: "billing@mail.stripe.com",
        name: "Stripe Billing",
        accountId: "work",
        localeCode: "en"
    )
    #expect(stripeDraft.accountId == "work")
    #expect(stripeDraft.conditions.count == 1)
    #expect(stripeDraft.conditions[0].field == .fromDomain)
    #expect(stripeDraft.conditions[0].op == .equals)
    #expect(stripeDraft.conditions[0].value == "mail.stripe.com")
    #expect(MailRuleHelper.clientValidationError(for: stripeDraft, localeCode: "en") == nil)

    // 2. Freemail domain -> targets exact from address instead of whole domain
    for freemail in [
        "alice@gmail.com",
        "bob@qq.com",
        "carol@icloud.com",
        "dave@outlook.com",
        "erin@hotmail.com",
        "frank@yahoo.com",
        "grace@163.com",
        "heidi@126.com",
    ] {
        let draft = MailRuleHelper.draftForSender(
            address: freemail,
            name: nil,
            accountId: nil,
            localeCode: "zh-Hans"
        )
        #expect(draft.conditions.count == 1)
        #expect(draft.conditions[0].field == .from, "Expected .from for freemail \(freemail)")
        #expect(draft.conditions[0].op == .equals)
        #expect(draft.conditions[0].value == freemail)
        #expect(MailRuleHelper.clientValidationError(for: draft, localeCode: "zh-Hans") == nil)
    }

    // 3. Validation mirrors Rust rules
    var invalid = stripeDraft
    invalid.name = "   "
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    invalid = stripeDraft
    invalid.name = String(repeating: "a", count: 121)
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    invalid = stripeDraft
    invalid.conditions = []
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    invalid = stripeDraft
    invalid.actions = []
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    invalid = stripeDraft
    invalid.conditions = [RuleCondition(field: .fromDomain, op: .equals, value: "bad domain")]
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    invalid = stripeDraft
    invalid.actions = [RuleAction(kind: .moveToFolder, value: "../Trash")]
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    invalid = stripeDraft
    invalid.actions = [RuleAction(kind: .setCategory, value: "invalid")]
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    invalid = stripeDraft
    invalid.actions = [RuleAction(kind: .markNeedsReply, value: "maybe")]
    #expect(MailRuleHelper.clientValidationError(for: invalid, localeCode: "en") != nil)

    // 4. Summaries & starter templates
    let enCond = MailRuleHelper.conditionSummary(for: stripeDraft, localeCode: "en")
    let zhCond = MailRuleHelper.conditionSummary(for: stripeDraft, localeCode: "zh-Hans")
    #expect(enCond.contains("mail.stripe.com"))
    #expect(zhCond.contains("mail.stripe.com"))

    let enAct = MailRuleHelper.actionSummary(for: stripeDraft, localeCode: "en")
    let zhAct = MailRuleHelper.actionSummary(for: stripeDraft, localeCode: "zh-Hans")
    #expect(!enAct.isEmpty)
    #expect(!zhAct.isEmpty)

    for locale in ["en", "zh-Hans"] {
        let templates = MailRuleHelper.starterTemplates(localeCode: locale)
        #expect(templates.count == 2)
        for tpl in templates {
            #expect(MailRuleHelper.clientValidationError(for: tpl, localeCode: locale) == nil)
        }
    }
}

@Test func mailRuleHelperNormalizesLooseAiInputsForEditor() {
    let loose = MailRule(
        id: "ai-draft-1",
        name: "  Clean promo & newsletters  ",
        enabled: true,
        accountId: nil,
        matchMode: .all,
        conditions: [
            RuleCondition(field: .hasAttachment, op: .equals, value: " TRUE "),
            RuleCondition(field: .hasUnsubscribe, op: .equals, value: "False"),
            RuleCondition(field: .category, op: .equals, value: " promo "),
            RuleCondition(field: .category, op: .isOp, value: "Newsletter"),
            RuleCondition(field: .fromDomain, op: .isOp, value: " @Mail.Stripe.COM. "),
            RuleCondition(field: .subject, op: .isOp, value: "  Invoice  "),
        ],
        actions: [
            RuleAction(kind: .markRead, value: "ignored"),
            RuleAction(kind: .star, value: "true"),
            RuleAction(kind: .archive, value: "Archive"),
            RuleAction(kind: .setCategory, value: " promo "),
            RuleAction(kind: .markNeedsReply, value: " TRUE "),
            RuleAction(kind: .moveToFolder, value: "  Finance/Receipts  "),
        ],
        stopProcessing: false,
        priority: 10
    )

    // Before normalization, loose category values ("promo") fail strict Swift validation
    #expect(MailRuleHelper.clientValidationError(for: loose, localeCode: "en") != nil)

    let normalized = MailRuleHelper.normalizedForEditor(loose)
    #expect(normalized.name == "Clean promo & newsletters")
    #expect(normalized.conditions[0].op == .isOp)
    #expect(normalized.conditions[0].value == "true")
    #expect(normalized.conditions[1].op == .isOp)
    #expect(normalized.conditions[1].value == "false")
    #expect(normalized.conditions[2].op == .isOp)
    #expect(normalized.conditions[2].value == "promotions")
    #expect(normalized.conditions[3].op == .isOp)
    #expect(normalized.conditions[3].value == "newsletters")
    #expect(normalized.conditions[4].op == .equals)
    #expect(normalized.conditions[4].value == "mail.stripe.com")
    #expect(normalized.conditions[5].op == .equals)
    #expect(normalized.conditions[5].value == "Invoice")

    #expect(normalized.actions[0].value == nil)
    #expect(normalized.actions[1].value == nil)
    #expect(normalized.actions[2].value == nil)
    #expect(normalized.actions[3].value == "promotions")
    #expect(normalized.actions[4].value == "true")
    #expect(normalized.actions[5].value == "Finance/Receipts")

    #expect(MailRuleHelper.clientValidationError(for: normalized, localeCode: "en") == nil)
}

@Test func plumeApiClientUnixSocketRoundTripsMailRulesContract() async throws {
    let sockPath = "/tmp/plume-rules-\(UUID().uuidString.prefix(8)).sock"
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
        let sampleRuleDict: [String: Any] = [
            "id": "rule-stripe-1",
            "name": "Star Stripe Invoices",
            "enabled": true,
            "account_id": "work",
            "match_mode": "all",
            "conditions": [
                ["field": "from_domain", "op": "equals", "value": "stripe.com"],
            ],
            "actions": [
                ["kind": "star", "value": NSNull()],
            ],
            "stop_processing": true,
            "priority": 10,
            "hit_count": 3,
            "last_hit_ts": 1_735_276_800,
            "created_at_ts": 1_735_000_000,
            "updated_at_ts": 1_735_276_800,
        ]
        let sampleMessageDict: [String: Any] = [
            "id": "work:INBOX:42",
            "account_id": "work",
            "folder_path": "INBOX",
            "uid": 42,
            "thread_id": "t-42",
            "subject": "Your Stripe Invoice",
            "from": ["name": "Stripe", "address": "billing@stripe.com"],
            "to": [["name": "Alice", "address": "alice@work.io"]],
            "date_ts": 1_735_276_800,
            "snippet": "Amount due $49",
            "is_read": false,
            "is_starred": false,
            "is_draft": false,
            "has_attachments": true,
            "needs_reply": false,
        ]

        for _ in 0..<6 {
            var pfd = pollfd(fd: listenFd, events: Int16(POLLIN), revents: 0)
            let ready = Darwin.poll(&pfd, 1, 30_000)
            guard ready > 0 else { break }

            let conn = Darwin.accept(listenFd, nil, nil)
            if conn < 0 { break }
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
                continue
            }
            let params = reqObj["params"] as? [String: Any] ?? [:]
            box.record(method: method, params: params)

            let resultObj: Any
            switch method {
            case "rules.list":
                resultObj = [sampleRuleDict]
            case "rules.upsert":
                resultObj = sampleRuleDict
            case "rules.delete":
                resultObj = ["deleted": true]
            case "rules.preview":
                resultObj = [
                    "matched_count": 1,
                    "samples": [sampleMessageDict],
                ]
            case "rules.run":
                resultObj = [
                    "matched_count": 1,
                    "affected_message_ids": ["work:INBOX:42"],
                    "affected_account_ids": ["work"],
                    "affected_messages": [
                        [
                            "message_id": "work:INBOX:42",
                            "account_id": "work",
                            "original_folder": "INBOX",
                            "uid": 42,
                            "marked_read": false,
                            "starred": true,
                            "moved_to_folder": NSNull(),
                            "category_changed": "primary",
                        ]
                    ],
                ]
            case "ai.parse_rule":
                resultObj = [
                    "rule": sampleRuleDict,
                    "explanation": "Stars invoices from stripe.com.",
                    "preview": [
                        "matched_count": 1,
                        "samples": [sampleMessageDict],
                    ],
                ]
            default:
                resultObj = NSNull()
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
    let draft = MailRule(
        id: "rule-stripe-1",
        name: "Star Stripe Invoices",
        enabled: true,
        accountId: "work",
        matchMode: .all,
        conditions: [RuleCondition(field: .fromDomain, op: .equals, value: "stripe.com")],
        actions: [RuleAction(kind: .star)],
        stopProcessing: true,
        priority: 10
    )

    let listed = try await client.listMailRules()
    let saved = try await client.upsertMailRule(draft)
    let preview = try await client.previewMailRule(draft, limit: 6)
    let runRes = try await client.runMailRule(id: "rule-stripe-1")
    let aiParsed = try await client.aiParseMailRule(prompt: "Star Stripe invoices", accountId: "work", targetLanguage: "en")
    let deleted = try await client.deleteMailRule(id: "rule-stripe-1")
    await box.waitFinished()

    #expect(listed.count == 1)
    #expect(listed[0].id == "rule-stripe-1")
    #expect(listed[0].hitCount == 3)
    #expect(saved.name == "Star Stripe Invoices")
    #expect(preview.matchedCount == 1)
    #expect(preview.samples.first?.id == "work:INBOX:42")
    #expect(runRes.matchedCount == 1)
    #expect(runRes.affectedMessageIds == ["work:INBOX:42"])
    #expect(runRes.affectedMessages.first?.starred == true)
    #expect(runRes.affectedMessages.first?.categoryChanged == .primary)
    #expect(aiParsed.rule.id == "rule-stripe-1")
    #expect(aiParsed.explanation == "Stars invoices from stripe.com.")
    #expect(aiParsed.preview.matchedCount == 1)
    #expect(deleted == true)

    let methods = box.requests.map(\.method)
    #expect(methods == ["rules.list", "rules.upsert", "rules.preview", "rules.run", "ai.parse_rule", "rules.delete"])
    #expect(box.requests[2].params["limit"] as? Int == 6)
    #expect(box.requests[3].params["rule_id"] as? String == "rule-stripe-1")
    #expect(box.requests[4].params["prompt"] as? String == "Star Stripe invoices")
    #expect(box.requests[4].params["account_id"] as? String == "work")
    #expect(box.requests[4].params["target_language"] as? String == "en")
    #expect(box.requests[5].params["rule_id"] as? String == "rule-stripe-1")
}

@Test func searchQueryParserParityAndChipMutations() throws {
    // 1. Full operator + quoted phrase + free-text parsing (parity with Rust plume-core::search)
    let raw = #"from:github TO:alice@example.com has:attachment is:unread is:starred category:primary after:2026-03-01 before:2026-03-31 account:demo-gmail "SQLite WAL" invoice"#
    let parsed = SearchQueryParser.parse(raw)
    #expect(parsed.from == ["github"])
    #expect(parsed.to == ["alice@example.com"])
    #expect(parsed.hasAttachment == true)
    #expect(parsed.isRead == false)
    #expect(parsed.isStarred == true)
    #expect(parsed.category == .primary)
    #expect(parsed.afterDate == "2026-03-01")
    #expect(parsed.afterTs == 1_772_323_200)
    #expect(parsed.beforeDate == "2026-03-31")
    #expect(parsed.beforeTs == 1_775_001_599)
    #expect(parsed.account == "demo-gmail")
    #expect(parsed.textTerms == ["SQLite WAL", "invoice"])
    #expect(!parsed.isEmpty)
    #expect(parsed.hasStructuredFilters)

    // 2. Quoted values with spaces & aliases (including ZH category aliases)
    let quoted = SearchQueryParser.parse(#"from:"Cloud Weekly" account:"Personal Gmail" has:attachments is:read category:推广 after:2024/02/29"#)
    #expect(quoted.from == ["Cloud Weekly"])
    #expect(quoted.account == "Personal Gmail")
    #expect(quoted.hasAttachment == true)
    #expect(quoted.isRead == true)
    #expect(quoted.category == .promotions)
    #expect(quoted.afterDate == "2024-02-29")
    #expect(quoted.afterTs == 1_709_164_800)

    // 3. Invalid dates, URLs, and unrecognized colons preserved as text_terms
    let fallback = SearchQueryParser.parse("Re: invoice https://example.com/a:b after:2023-02-29 before:2026-13-01 is:unknown from:")
    #expect(!fallback.hasStructuredFilters)
    #expect(fallback.textTerms == [
        "Re:",
        "invoice",
        "https://example.com/a:b",
        "after:2023-02-29",
        "before:2026-13-01",
        "is:unknown",
        "from:",
    ])

    // 4. Canonical serialization round-trip idempotence
    let messy = #"invoice account:"Personal Gmail" from:"Cloud Weekly" from:stripe is:unread is:starred has:attachment category:promotions after:2026/01/05 before:2026-01-12 "SQLite WAL" 发票"#
    let p1 = SearchQueryParser.parse(messy)
    let serialized = p1.toQueryString()
    #expect(serialized == #"from:"Cloud Weekly" from:stripe has:attachment is:unread is:starred category:promotions after:2026-01-05 before:2026-01-12 account:"Personal Gmail" invoice "SQLite WAL" 发票"#)
    let p2 = SearchQueryParser.parse(serialized)
    #expect(p2 == p1)
    #expect(p2.toQueryString() == serialized)

    // 5. Chip extraction, add, update, and remove
    let chips = SearchQueryParser.extractChips(from: #"from:github from:"Cloud Weekly" has:attachment is:unread category:promotions after:2026-12-23 invoice"#)
    #expect(chips.count == 6)
    #expect(chips[0].kind == .from && chips[0].value == "github")
    #expect(chips[1].kind == .from && chips[1].value == "Cloud Weekly")
    #expect(chips[2].kind == .hasAttachment)
    #expect(chips[3].kind == .readState && chips[3].value == "unread")
    #expect(chips[4].kind == .category && chips[4].value == "promotions")
    #expect(chips[5].kind == .after && chips[5].value == "2026-12-23")

    // Remove second from chip -> keeps first from + all other chips + text term
    let afterRemove = SearchQueryParser.removingChip(chips[1], from: #"from:github from:"Cloud Weekly" has:attachment is:unread category:promotions after:2026-12-23 invoice"#)
    #expect(afterRemove == "from:github has:attachment is:unread category:promotions after:2026-12-23 invoice")

    // Update category chip from promotions -> primary
    let afterUpdate = SearchQueryParser.updatingChip(chips[4], newValue: "primary", in: afterRemove)
    #expect(afterUpdate == "from:github has:attachment is:unread category:primary after:2026-12-23 invoice")

    // Update readState chip unread -> read
    let readChip = SearchQueryParser.extractChips(from: afterUpdate).first { $0.kind == .readState }!
    let afterReadToggle = SearchQueryParser.updatingChip(readChip, newValue: "read", in: afterUpdate)
    #expect(afterReadToggle == "from:github has:attachment is:read category:primary after:2026-12-23 invoice")

    // Add starred chip
    let withStar = SearchQueryParser.applyingChip(SearchFilterChip(kind: .starred, value: "true"), to: afterReadToggle)
    #expect(withStar == "from:github has:attachment is:read is:starred category:primary after:2026-12-23 invoice")

    // 6. AiParseSearchResult Codable decoding
    let aiJson = """
    {
      "structured_query": "from:github has:attachment is:unread after:2026-12-23",
      "parsed": {
        "from": ["github"],
        "to": [],
        "has_attachment": true,
        "is_read": false,
        "is_starred": null,
        "category": null,
        "after_date": "2026-12-23",
        "after_ts": 1766448000,
        "before_date": null,
        "before_ts": null,
        "account": null,
        "text_terms": []
      },
      "explanation": "Matched unread GitHub emails with attachments since 2026-12-23."
    }
    """.data(using: .utf8)!
    let decoded = try JSONDecoder().decode(AiParseSearchResult.self, from: aiJson)
    #expect(decoded.structuredQuery == "from:github has:attachment is:unread after:2026-12-23")
    #expect(decoded.parsed.from == ["github"])
    #expect(decoded.parsed.hasAttachment == true)
    #expect(decoded.parsed.isRead == false)
    #expect(decoded.parsed.afterDate == "2026-12-23")
    #expect(decoded.parsed.afterTs == 1_766_448_000)
    #expect(decoded.explanation.contains("GitHub"))

    // 7. Launch options --search & PLUME_SEARCH
    let cliSearch = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp", "--demo", "--search", "from:github has:attachment is:unread"],
        environment: [:]
    )
    #expect(cliSearch.initialSearchQuery == "from:github has:attachment is:unread")

    let envSearch = PlumeLaunchOptions.parse(
        arguments: ["PlumeApp"],
        environment: ["PLUME_SEARCH": "category:promotions is:starred"]
    )
    #expect(envSearch.initialSearchQuery == "category:promotions is:starred")

    // 8. Localized chip labels resolve cleanly in EN & ZH
    let allSampleChips: [SearchFilterChip] = [
        SearchFilterChip(kind: .from, value: "github"),
        SearchFilterChip(kind: .to, value: "alice@example.com"),
        SearchFilterChip(kind: .hasAttachment, value: "true"),
        SearchFilterChip(kind: .readState, value: "unread"),
        SearchFilterChip(kind: .readState, value: "read"),
        SearchFilterChip(kind: .starred, value: "true"),
        SearchFilterChip(kind: .category, value: "primary"),
        SearchFilterChip(kind: .after, value: "2026-12-23"),
        SearchFilterChip(kind: .before, value: "2026-12-30"),
        SearchFilterChip(kind: .account, value: "demo-gmail"),
    ]
    for locale in AppLanguage.supportedLocaleCodes {
        for chip in allSampleChips {
            let label = chip.localizedLabel(localeCode: locale, accountDisplayName: "Personal Gmail")
            #expect(!label.hasPrefix("search.chip."), "Unresolved chip label for \(chip.kind) in \(locale): \(label)")
            #expect(!label.isEmpty)
        }
    }
}

@Test func plumeApiClientUnixSocketRoundTripsAiParseSearchContract() async throws {
    let sockPath = "/tmp/plume-search-\(UUID().uuidString.prefix(8)).sock"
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
        var method: String?
        var params: [String: Any] = [:]
        var completion: (() -> Void)?
        var finished = false

        func record(method: String, params: [String: Any]) {
            lock.lock()
            self.method = method
            self.params = params
            lock.unlock()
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

        let resultObj: [String: Any] = [
            "structured_query": "from:github has:attachment is:unread after:2026-12-23",
            "parsed": [
                "from": ["github"],
                "to": [],
                "has_attachment": true,
                "is_read": false,
                "is_starred": NSNull(),
                "category": NSNull(),
                "after_date": "2026-12-23",
                "after_ts": 1_766_448_000,
                "before_date": NSNull(),
                "before_ts": NSNull(),
                "account": NSNull(),
                "text_terms": [],
            ],
            "explanation": "解析为：GitHub 发来、含附件、未读、2026-12-23 之后的邮件",
        ]
        let respObj: [String: Any] = ["id": id, "result": resultObj]
        if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
            respData.append(0x0A)
            _ = respData.withUnsafeBytes { ptr in
                Darwin.write(conn, ptr.baseAddress, respData.count)
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let result = try await client.aiParseSearch(
        query: "上周 GitHub 发来的带附件未读邮件",
        locale: "zh-Hans",
        todayDate: "2026-12-30"
    )
    await box.waitFinished()

    #expect(box.method == "ai.parse_search")
    #expect(box.params["query"] as? String == "上周 GitHub 发来的带附件未读邮件")
    #expect(box.params["locale"] as? String == "zh-Hans")
    #expect(box.params["today_date"] as? String == "2026-12-30")
    #expect(result.structuredQuery == "from:github has:attachment is:unread after:2026-12-23")
    #expect(result.parsed.from == ["github"])
    #expect(result.parsed.hasAttachment == true)
    #expect(result.parsed.isRead == false)
    #expect(result.parsed.afterDate == "2026-12-23")
    #expect(result.explanation.contains("GitHub"))
}

@Test func searchCategoryAliasParityOperatorQuotingAndChipIdUniqueness() {
    // 1. Unified category alias table (exact parity with Rust plume-core & plume-ai)
    let expectedAliases: [(MailCategory, [String])] = [
        (.primary, ["primary", "MAIN", "important", "主要", "重要"]),
        (.promotions, ["promotions", "promotion", "promo", "ads", "ad", "推广", "促销", "广告"]),
        (.newsletters, ["newsletters", "newsletter", "subscriptions", "subscription", "订阅", "通讯", "简报"]),
        (.updates, ["updates", "update", "notifications", "notification", "更新", "通知", "动态"]),
    ]
    for (expected, aliases) in expectedAliases {
        for raw in aliases {
            let parsed = SearchQueryParser.parse("category:\(raw)")
            #expect(parsed.category == expected, "Expected \(expected) for alias \(raw)")
        }
    }

    // 2. Operator-like textTerms are quoted by toQueryString() so parse(toQueryString(q)) == q
    let q = StructuredSearchQuery(textTerms: [
        "from:github",
        "TO:alice@example.com",
        "has:attachment",
        "IS:unread",
        "category:primary",
        "after:2026-03-01",
        "before:2026-03-31",
        "account:work",
        "from:",
        "foo:bar",
        "plain",
    ])
    let serialized = q.toQueryString()
    #expect(
        serialized
            == #""from:github" "TO:alice@example.com" "has:attachment" "IS:unread" "category:primary" "after:2026-03-01" "before:2026-03-31" "account:work" from: foo:bar plain"#
    )
    let reparsed = SearchQueryParser.parse(serialized)
    #expect(reparsed == q)
    #expect(reparsed.toQueryString() == serialized)

    // 3. SearchFilterChip.id includes value for .from and .to so edits produce fresh identities
    let fromChipA = SearchFilterChip(kind: .from, value: "github", occurrenceIndex: 0)
    let fromChipB = SearchFilterChip(kind: .from, value: "stripe", occurrenceIndex: 0)
    let toChip = SearchFilterChip(kind: .to, value: "bob@example.com", occurrenceIndex: 1)
    #expect(fromChipA.id == "from:0:github")
    #expect(fromChipB.id == "from:0:stripe")
    #expect(fromChipA.id != fromChipB.id)
    #expect(toChip.id == "to:1:bob@example.com")
}
