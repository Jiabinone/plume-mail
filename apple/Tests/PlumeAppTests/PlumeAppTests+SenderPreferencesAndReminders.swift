import Darwin
import Foundation
import Testing
import PlumeModels
import PlumeAppCore
import PlumeClient

@Test func senderPreferenceResolverFollowsStrictPrecedenceMatrix() throws {
    let englishNewsletter = "This week in Swift: concurrency improvements, package manager updates, and release notes."
    let chineseEmail = "你好，明天的产品评审会已调整至下午三点，请准时参加。"

    // 1. Codable round-trip with snake_case JSON keys
    let rawJson = """
    {
      "sender_addr": "news@swift.org",
      "auto_translate": true,
      "display_mode": "bilingual",
      "engine": "ai",
      "force_light_paper": true,
      "updated_at_ts": 1735276800
    }
    """.data(using: .utf8)!
    let decoded = try JSONDecoder().decode(SenderPreference.self, from: rawJson)
    #expect(decoded.id == "news@swift.org")
    #expect(decoded.senderAddr == "news@swift.org")
    #expect(decoded.autoTranslate == true)
    #expect(decoded.displayMode == "bilingual")
    #expect(decoded.engine == "ai")
    #expect(decoded.forceLightPaper == true)
    #expect(decoded.updatedAtTs == 1_735_276_800)

    // 2. Always translate (sender override = true) overrides globalAutoTranslateForeign = false
    let alwaysPref = SenderPreference(
        senderAddr: "news@swift.org",
        autoTranslate: true,
        displayMode: "bilingual",
        engine: "ai",
        forceLightPaper: true
    )
    let resolvedAlways = SenderPreferenceResolver.resolve(
        senderPreference: alwaysPref,
        globalAutoTranslateForeign: false,
        globalEngine: .system,
        textSample: englishNewsletter,
        nativeTarget: .zhHans
    )
    #expect(resolvedAlways.shouldAutoTranslate == true)
    #expect(resolvedAlways.targetLanguage == .zhHans)
    #expect(resolvedAlways.engine == .ai)
    #expect(resolvedAlways.displayMode == .bilingual)
    #expect(resolvedAlways.forceLightPaper == true)

    // 3. Never translate (sender override = false) overrides globalAutoTranslateForeign = true
    let neverPref = SenderPreference(
        senderAddr: "alerts@github.com",
        autoTranslate: false,
        displayMode: nil,
        engine: nil,
        forceLightPaper: false
    )
    let resolvedNever = SenderPreferenceResolver.resolve(
        senderPreference: neverPref,
        globalAutoTranslateForeign: true,
        globalEngine: .ai,
        textSample: englishNewsletter,
        nativeTarget: .zhHans
    )
    #expect(resolvedNever.shouldAutoTranslate == false)
    #expect(resolvedNever.engine == .ai)
    #expect(resolvedNever.displayMode == .translated)
    #expect(resolvedNever.forceLightPaper == false)

    // 4. Inherit global (senderPreference = nil or autoTranslate = nil): translates foreign, skips native
    let resolvedInheritForeign = SenderPreferenceResolver.resolve(
        senderPreference: nil,
        globalAutoTranslateForeign: true,
        globalEngine: .system,
        textSample: englishNewsletter,
        nativeTarget: .zhHans
    )
    #expect(resolvedInheritForeign.shouldAutoTranslate == true)
    #expect(resolvedInheritForeign.targetLanguage == .zhHans)
    #expect(resolvedInheritForeign.engine == .system)
    #expect(resolvedInheritForeign.displayMode == .translated)
    #expect(resolvedInheritForeign.forceLightPaper == false)

    let resolvedInheritNative = SenderPreferenceResolver.resolve(
        senderPreference: nil,
        globalAutoTranslateForeign: true,
        globalEngine: .system,
        textSample: chineseEmail,
        nativeTarget: .zhHans
    )
    #expect(resolvedInheritNative.shouldAutoTranslate == false)
    #expect(resolvedInheritNative.targetLanguage == .en)

    // 5. Explicit Dark Adaptive override (forceLightPaper = false) vs Light Paper (true) & in-session manual override precedence
    let resolvedManualOverride = SenderPreferenceResolver.resolve(
        senderPreference: alwaysPref,
        globalAutoTranslateForeign: true,
        globalEngine: .system,
        textSample: englishNewsletter,
        nativeTarget: .zhHans,
        sessionManualAutoTranslate: false,
        sessionManualDisplayMode: .original,
        sessionManualEngine: .system,
        sessionManualForceLightPaper: false
    )
    #expect(resolvedManualOverride.shouldAutoTranslate == false)
    #expect(resolvedManualOverride.displayMode == .original)
    #expect(resolvedManualOverride.engine == .system)
    #expect(resolvedManualOverride.forceLightPaper == false)
}

@Test func plumeApiClientUnixSocketRoundTripsSenderPreferencesContract() async throws {
    let sockPath = "/tmp/plume-sprefs-\(UUID().uuidString.prefix(8)).sock"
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
        var methods: [String] = []
        var store: [String: [String: Any]] = [:]
    }
    let box = Box()

    let serverTask = startDedicatedThread {
        for _ in 0..<5 {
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
            box.methods.append(method)

            let resultAny: Any
            switch method {
            case "sender_prefs.upsert":
                if var pref = params["preference"] as? [String: Any],
                   let rawAddr = pref["sender_addr"] as? String {
                    let norm = rawAddr.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    pref["sender_addr"] = norm
                    pref["updated_at_ts"] = 1_735_276_900
                    let hasAny = pref["auto_translate"] != nil && !(pref["auto_translate"] is NSNull)
                        || pref["display_mode"] != nil && !(pref["display_mode"] is NSNull)
                        || pref["engine"] != nil && !(pref["engine"] is NSNull)
                        || pref["force_light_paper"] != nil && !(pref["force_light_paper"] is NSNull)
                    if hasAny {
                        box.store[norm] = pref
                        resultAny = ["preference": pref]
                    } else {
                        box.store.removeValue(forKey: norm)
                        resultAny = ["preference": NSNull()]
                    }
                } else {
                    resultAny = ["preference": NSNull()]
                }
            case "sender_prefs.get":
                let norm = (params["sender_addr"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let prefValue: Any = box.store[norm] ?? NSNull()
                resultAny = ["preference": prefValue]
            case "sender_prefs.list":
                resultAny = Array(box.store.values)
            case "sender_prefs.delete":
                let norm = (params["sender_addr"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let existed = box.store.removeValue(forKey: norm) != nil
                resultAny = ["deleted": existed]
            default:
                resultAny = [:]
            }

            let respObj: [String: Any] = ["id": id, "result": resultAny]
            if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
                respData.append(0x0A)
                _ = respData.withUnsafeBytes { ptr in
                    Darwin.write(conn, ptr.baseAddress, respData.count)
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))

    // 1. Upsert
    let input = SenderPreference(
        senderAddr: "News@Swift.ORG",
        autoTranslate: true,
        displayMode: "bilingual",
        engine: "ai",
        forceLightPaper: true
    )
    let saved = try await client.upsertSenderPreference(input)
    #expect(saved?.senderAddr == "news@swift.org")
    #expect(saved?.autoTranslate == true)
    #expect(saved?.displayMode == "bilingual")
    #expect(saved?.engine == "ai")
    #expect(saved?.forceLightPaper == true)
    #expect(saved?.updatedAtTs == 1_735_276_900)

    // 2. Get
    let fetched = try await client.getSenderPreference(senderAddr: "NEWS@SWIFT.ORG")
    #expect(fetched == saved)

    // 3. List
    let listed = try await client.listSenderPreferences()
    #expect(listed == [saved].compactMap { $0 })

    // 4. Delete
    let deleted = try await client.deleteSenderPreference(senderAddr: "news@swift.org")
    #expect(deleted == true)

    // 5. Get after delete returns nil
    let missing = try await client.getSenderPreference(senderAddr: "news@swift.org")
    #expect(missing == nil)

    await serverTask.value
    #expect(box.methods == [
        "sender_prefs.upsert",
        "sender_prefs.get",
        "sender_prefs.list",
        "sender_prefs.delete",
        "sender_prefs.get",
    ])
}

@Test func senderPreferenceUXLocalizationAndPartialMergeRulesWorkCleanly() {
    // 1. Partial preference (Light Paper only) inherits global auto-translate & engine
    let lightPaperOnly = SenderPreference(
        senderAddr: SenderPreference.normalizedAddress("  Newsletter@Example.COM "),
        autoTranslate: nil,
        displayMode: nil,
        engine: nil,
        forceLightPaper: true
    )
    #expect(lightPaperOnly.senderAddr == "newsletter@example.com")
    #expect(!lightPaperOnly.isEmpty)

    let resolvedPartial = SenderPreferenceResolver.resolve(
        senderPreference: lightPaperOnly,
        globalAutoTranslateForeign: true,
        globalEngine: .ai,
        textSample: "Weekly engineering digest with release notes and benchmarks.",
        nativeTarget: .zhHans
    )
    #expect(resolvedPartial.shouldAutoTranslate == true)
    #expect(resolvedPartial.engine == .ai)
    #expect(resolvedPartial.displayMode == .translated)
    #expect(resolvedPartial.forceLightPaper == true)

    // Clearing forceLightPaper back to nil leaves an empty preference eligible for pruning
    var cleared = lightPaperOnly
    cleared.forceLightPaper = nil
    #expect(cleared.isEmpty)

    // 2. All per-sender UX & Settings localization keys resolve cleanly in both EN and ZH-Hans
    let requiredKeys = [
        "toast.sender_pref_saved",
        "toast.sender_pref_reset",
        "translation.sender_pref.section",
        "translation.sender_pref.remember_current",
        "translation.sender_pref.never_auto",
        "translation.sender_pref.reset",
        "translation.sender_pref.active_hint",
        "settings.sender_prefs.section",
        "settings.sender_prefs.empty_title",
        "settings.sender_prefs.empty_desc",
        "settings.sender_prefs.badge.always_translate",
        "settings.sender_prefs.badge.never_translate",
        "settings.sender_prefs.badge.light_paper",
        "settings.sender_prefs.badge.dark_adaptive",
        "settings.sender_prefs.reset_help",
    ]
    for locale in AppLanguage.supportedLocaleCodes {
        for key in requiredKeys {
            let value = L10n.string(key, localeCode: locale)
            #expect(value != key, "Missing localization for \(key) in \(locale)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        let formatted = L10n.format("settings.sender_prefs.section", localeCode: locale, Int64(3))
        #expect(formatted.contains("3"), "Expected count in formatted header for \(locale): \(formatted)")
    }
}

@Test func senderPreferenceEncodeExplicitlyEmitsNullForClearedOptionalFields() throws {
    let pref = SenderPreference(
        senderAddr: "alice@example.com",
        autoTranslate: nil,
        displayMode: nil,
        engine: nil,
        forceLightPaper: true,
        updatedAtTs: 42
    )
    let data = try JSONEncoder().encode(pref)
    let obj = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(obj["sender_addr"] as? String == "alice@example.com")
    #expect(obj["force_light_paper"] as? Bool == true)
    #expect(obj["auto_translate"] is NSNull)
    #expect(obj["display_mode"] is NSNull)
    #expect(obj["engine"] is NSNull)

    // Clearing all 4 fields must explicitly encode all 4 keys as JSON null so daemon auto-prunes
    let cleared = SenderPreference(
        senderAddr: "alice@example.com",
        autoTranslate: nil,
        displayMode: nil,
        engine: nil,
        forceLightPaper: nil
    )
    let clearedData = try JSONEncoder().encode(cleared)
    let clearedObj = try #require(try JSONSerialization.jsonObject(with: clearedData) as? [String: Any])
    #expect(clearedObj["auto_translate"] is NSNull)
    #expect(clearedObj["display_mode"] is NSNull)
    #expect(clearedObj["engine"] is NSNull)
    #expect(clearedObj["force_light_paper"] is NSNull)
}

@Test func reminderTimeFormatterAndSnoozeExpiredSubjectDecodeWorkCleanly() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 0)!
    // Monday, 2026-06-15 10:00 UTC
    let now = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 10, minute: 0))!
    let todayEvening = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 18, minute: 30))!
    let tomorrowMorning = calendar.date(from: DateComponents(year: 2026, month: 6, day: 16, hour: 9, minute: 0))!
    let nextWeek = calendar.date(from: DateComponents(year: 2026, month: 6, day: 22, hour: 14, minute: 15))!

    #expect(ReminderTimeFormatter.compactLabel(until: todayEvening, now: now, localeCode: "zh-Hans", calendar: calendar) == "今天 18:30")
    #expect(ReminderTimeFormatter.compactLabel(until: tomorrowMorning, now: now, localeCode: "zh-Hans", calendar: calendar) == "明天 09:00")
    #expect(ReminderTimeFormatter.compactLabel(until: nextWeek, now: now, localeCode: "zh-Hans", calendar: calendar) == "6月22日 14:15")

    #expect(ReminderTimeFormatter.compactLabel(until: todayEvening, now: now, localeCode: "en", calendar: calendar) == "Today 18:30")
    #expect(ReminderTimeFormatter.compactLabel(until: tomorrowMorning, now: now, localeCode: "en", calendar: calendar) == "Tomorrow 09:00")
    #expect(ReminderTimeFormatter.compactLabel(until: nextWeek, now: now, localeCode: "en", calendar: calendar) == "Jun 22 14:15")

    // SnoozeExpired decodes both legacy (without subject) and enriched (with subject)
    let enrichedJson = #"{"type":"snooze_expired","message_id":"acc:INBOX:1","account_id":"acc","subject":"Q4 Review"}"#.data(using: .utf8)!
    if case let .snoozeExpired(mid, aid, subject) = DaemonEvent.decode(from: enrichedJson) {
        #expect(mid == "acc:INBOX:1")
        #expect(aid == "acc")
        #expect(subject == "Q4 Review")
    } else {
        Issue.record("Expected enriched snoozeExpired event")
    }

    let legacyJson = #"{"type":"snooze_expired","message_id":"acc:INBOX:2","account_id":"acc"}"#.data(using: .utf8)!
    if case let .snoozeExpired(mid, aid, subject) = DaemonEvent.decode(from: legacyJson) {
        #expect(mid == "acc:INBOX:2")
        #expect(aid == "acc")
        #expect(subject == nil)
    } else {
        Issue.record("Expected legacy snoozeExpired event")
    }
}

@Test func plumeApiClientUnixSocketRoundTripsFollowUpAndSnoozeContract() async throws {
    let sockPath = "/tmp/plume-followup-\(UUID().uuidString.prefix(8)).sock"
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
        for _ in 0..<2 {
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
                  let method = reqObj["method"] as? String,
                  let params = reqObj["params"] as? [String: Any] else {
                continue
            }
            box.requests.append(reqObj)

            let followUpTs: Any = (method == "followup.set") ? (params["remind_at_ts"] ?? NSNull()) : NSNull()
            let summaryObj: [String: Any] = [
                "id": "acc:Sent:9",
                "account_id": "acc",
                "folder_path": "Sent",
                "uid": 9,
                "thread_id": "t-9",
                "subject": "Proposal",
                "from": ["address": "me@company.com"],
                "to": [["address": "partner@client.com"]],
                "date_ts": 1_735_276_800,
                "snippet": "Hello",
                "is_read": true,
                "is_starred": false,
                "is_draft": false,
                "has_attachments": false,
                "needs_reply": false,
                "follow_up_at_ts": followUpTs,
            ]
            let respObj: [String: Any] = ["id": id, "result": summaryObj]
            if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
                respData.append(0x0A)
                _ = respData.withUnsafeBytes { ptr in
                    Darwin.write(conn, ptr.baseAddress, respData.count)
                }
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let setRes = try await client.setFollowUp(messageId: "acc:Sent:9", remindAtTs: 1_735_536_000)
    #expect(setRes.followUpAtTs == 1_735_536_000)

    let dismissed = try await client.dismissFollowUp(messageId: "acc:Sent:9")
    #expect(dismissed.followUpAtTs == nil)

    await serverTask.value
    #expect(box.requests.map { $0["method"] as? String } == ["followup.set", "followup.dismiss"])
    let setParams = box.requests[0]["params"] as? [String: Any]
    #expect(setParams?["message_id"] as? String == "acc:Sent:9")
    #expect(setParams?["remind_at_ts"] as? Int == 1_735_536_000)
}

@Test func composePolishStreamParserAndEventDecodingWorkCleanly() {
    // Body-only strips markdown fences
    let fenced = ComposePolishStreamParser.parse("```\nPolished body text.\n```", includeSubject: false)
    #expect(fenced.subject == nil)
    #expect(fenced.body == "Polished body text.")

    // Partial prefix while streaming does not flash raw "SUBJ"
    let partial = ComposePolishStreamParser.parse("SUBJ", includeSubject: true)
    #expect(partial.subject == nil)
    #expect(partial.body == "")

    // Subject + separator + body
    let full = ComposePolishStreamParser.parse(
        "SUBJECT: Launch Sync — Tue 10:00 AM\n---\nHi Alex,\n\nPlease confirm Tuesday at 10:00 AM.",
        includeSubject: true
    )
    #expect(full.subject == "Launch Sync — Tue 10:00 AM")
    #expect(full.body == "Hi Alex,\n\nPlease confirm Tuesday at 10:00 AM.")

    // Chinese subject prefix
    let zh = ComposePolishStreamParser.parse(
        "主题：下周评审时间确认\n---\n您好，请确认周二上午 10:00。",
        includeSubject: true
    )
    #expect(zh.subject == "下周评审时间确认")
    #expect(zh.body == "您好，请确认周二上午 10:00。")

    // DaemonEvent.decode handles polish_text completion & error payloads
    let completedJson = """
    {"type":"ai_stream_completed","stream_id":"pol-1","message_id":"compose:polish","kind":"polish_text","result":{"subject":"Polished Subject","body":"Polished Body"}}
    """
    let completedEv = DaemonEvent.decode(from: Data(completedJson.utf8))
    if case let .aiStreamCompleted(streamId, messageId, kind, summaryResult, draftResult) = completedEv {
        #expect(streamId == "pol-1")
        #expect(messageId == "compose:polish")
        #expect(kind == "polish_text")
        #expect(summaryResult == nil)
        #expect(draftResult?.subject == "Polished Subject")
        #expect(draftResult?.body == "Polished Body")
    } else {
        Issue.record("Expected aiStreamCompleted for polish_text, got \(completedEv)")
    }
}

@Test func aiPolishTextStreamClientContractSendsExpectedRpcParams() async throws {
    let short = String(UUID().uuidString.prefix(8))
    let sockPath = "/tmp/plume-pol-\(short).sock"
    unlink(sockPath)
    defer { unlink(sockPath) }
    let listenFd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    #expect(listenFd >= 0)
    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = sockPath.utf8CString
    withUnsafeMutablePointer(to: &addr.sun_path) { sunPathPtr in
        sunPathPtr.withMemoryRebound(to: CChar.self, capacity: pathBytes.count) { dst in
            for i in 0..<pathBytes.count {
                dst[i] = pathBytes[i]
            }
        }
    }
    let bindOk = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(listenFd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
        }
    }
    #expect(bindOk == 0)
    #expect(Darwin.listen(listenFd, 4) == 0)

    final class RequestBox: @unchecked Sendable {
        var request: [String: Any]? = nil
    }
    let box = RequestBox()

    let serverTask = startDedicatedThread {
        defer { Darwin.close(listenFd) }
        let conn = Darwin.accept(listenFd, nil, nil)
        guard conn >= 0 else { return }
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
              let id = reqObj["id"] as? String else {
            return
        }
        box.request = reqObj
        let respObj: [String: Any] = ["id": id, "result": ["stream_id": "polish-rpc-42"]]
        if var respData = try? JSONSerialization.data(withJSONObject: respObj) {
            respData.append(0x0A)
            _ = respData.withUnsafeBytes { ptr in
                Darwin.write(conn, ptr.baseAddress, respData.count)
            }
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let res = try await client.aiPolishTextStream(
        subject: "Launch Sync",
        body: "Please confirm Tuesday 10:00 AM.",
        style: .professional,
        includeSubject: true,
        streamId: "polish-rpc-42"
    )
    #expect(res.streamId == "polish-rpc-42")

    await serverTask.value
    #expect(box.request?["method"] as? String == "ai.polish_text_stream")
    let params = box.request?["params"] as? [String: Any]
    #expect(params?["subject"] as? String == "Launch Sync")
    #expect(params?["body"] as? String == "Please confirm Tuesday 10:00 AM.")
    #expect(params?["style"] as? String == "professional")
    #expect(params?["include_subject"] as? Bool == true)
    #expect(params?["stream_id"] as? String == "polish-rpc-42")
}

@Test func followUpEmptyCopyMatchesComposeToggle() {
    let zhEmpty = L10n.string("followup.empty.description", localeCode: "zh-Hans")
    let zhToggle = L10n.format("compose.followup_toggle", localeCode: "zh-Hans", Int64(3))
    #expect(zhToggle == "3 天无回复提醒")
    #expect(zhEmpty.contains("无回复提醒"))
    #expect(!zhEmpty.contains("无回复提醒跟进"))

    let enEmpty = L10n.string("followup.empty.description", localeCode: "en")
    let enToggle = L10n.format("compose.followup_toggle", localeCode: "en", Int64(3))
    #expect(enToggle == "Follow-up in 3d")
    #expect(enEmpty.contains("Follow-up"))
    #expect(!enEmpty.contains("Follow-up if no reply"))
}
