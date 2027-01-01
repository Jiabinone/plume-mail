import Darwin
import Foundation
import Testing
import PlumeModels
@testable import PlumeAppCore
import PlumeReaderKit
import PlumeClient
@testable import PlumeApp

private final class BulkTestRpcGate: @unchecked Sendable {
    private let cond = NSCondition()
    private var arrived = false
    private var released = false

    func signalArrived() {
        cond.lock()
        arrived = true
        cond.broadcast()
        cond.unlock()
    }

    func waitArrived(timeout: TimeInterval = 2.0) async {
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let deadline = Date().addingTimeInterval(timeout)
                self.cond.lock()
                while !self.arrived && Date() < deadline {
                    self.cond.wait(until: deadline)
                }
                self.cond.unlock()
                cont.resume()
            }
        }
    }

    func waitRelease(timeout: TimeInterval = 2.0) {
        let deadline = Date().addingTimeInterval(timeout)
        cond.lock()
        while !released && Date() < deadline {
            cond.wait(until: deadline)
        }
        cond.unlock()
    }

    func signalRelease() {
        cond.lock()
        released = true
        cond.broadcast()
        cond.unlock()
    }
}

private struct BulkRpcRequest: Decodable {
    let id: String
    let method: String
    let params: [String: BulkJsonValue]?
}

private enum BulkJsonValue: Decodable, Sendable {
    case string(String)
    case bool(Bool)
    case int(Int)
    case double(Double)
    case null
    case other

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let s = try? c.decode(String.self) { self = .string(s) }
        else if let b = try? c.decode(Bool.self) { self = .bool(b) }
        else if let i = try? c.decode(Int.self) { self = .int(i) }
        else if let d = try? c.decode(Double.self) { self = .double(d) }
        else { self = .other }
    }

    var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }

    var boolValue: Bool? {
        if case .bool(let b) = self { return b }
        return nil
    }
}

private struct BulkRpcSuccess<T: Encodable>: Encodable {
    let id: String
    let result: T
}

private struct BulkRpcErrorBody: Encodable {
    let code: Int
    let message: String
}

private struct BulkRpcError<E: Encodable>: Encodable {
    let id: String
    let error: E
}

private struct RecordedBulkCall: Sendable {
    let method: String
    let params: [String: BulkJsonValue]
}

private final class SubscriptionMockRpcServer: @unchecked Sendable {
    let socketPath: String
    private let listenFd: Int32
    private let stopBox = StopBox()
    private let recorder = CallsRecorder()

    private final class CallsRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var calls: [RecordedBulkCall] = []

        func record(method: String, params: [String: BulkJsonValue]) {
            lock.lock()
            calls.append(RecordedBulkCall(method: method, params: params))
            lock.unlock()
        }

        func matching(named method: String) -> [RecordedBulkCall] {
            lock.lock()
            defer { lock.unlock() }
            return calls.filter { $0.method == method }
        }
    }

    private final class StopBox: @unchecked Sendable {
        private let lock = NSLock()
        private var flag = false
        var isStopped: Bool {
            lock.lock()
            defer { lock.unlock() }
            return flag
        }
        func stop() {
            lock.lock()
            flag = true
            lock.unlock()
        }
    }

    init(
        label: String,
        handler: @escaping @Sendable (_ method: String, _ params: [String: BulkJsonValue], _ reqId: String) -> Data
    ) throws {
        self.socketPath = "/tmp/plume-subs-bulk-\(label)-\(UUID().uuidString.prefix(8)).sock"
        unlink(socketPath)
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw PlumeClientError.connectionFailed("socket() failed: errno \(errno)")
        }
        var noSigPipe: Int32 = 1
        _ = Darwin.setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(socketPath.utf8)
        withUnsafeMutableBytes(of: &addr.sun_path) { buf in
            for (i, b) in pathBytes.enumerated() { buf[i] = b }
            buf[pathBytes.count] = 0
        }
        let bindRes = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.bind(fd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bindRes == 0, Darwin.listen(fd, 16) == 0 else {
            let err = errno
            Darwin.close(fd)
            throw PlumeClientError.connectionFailed("bind/listen failed: errno \(err)")
        }
        self.listenFd = fd

        let box = self.stopBox
        let rec = self.recorder
        Thread.detachNewThread {
            while !box.isStopped {
                let conn = Self.acceptConnection(listenFd: fd, timeoutMs: 10)
                guard conn >= 0 else { continue }
                Thread.detachNewThread {
                    defer { Darwin.close(conn) }
                    guard let reqData = Self.readLine(fd: conn),
                          let req = try? JSONDecoder().decode(BulkRpcRequest.self, from: reqData) else {
                        return
                    }
                    let params = req.params ?? [:]
                    rec.record(method: req.method, params: params)
                    var resp = handler(req.method, params, req.id)
                    resp.append(0x0A)
                    Self.writeAll(fd: conn, data: resp)
                }
            }
        }
    }

    func calls(named method: String) -> [RecordedBulkCall] {
        recorder.matching(named: method)
    }

    func stop() {
        stopBox.stop()
        Darwin.close(listenFd)
        unlink(socketPath)
    }

    private static func acceptConnection(listenFd: Int32, timeoutMs: Int32) -> Int32 {
        var pfd = pollfd(fd: listenFd, events: Int16(POLLIN), revents: 0)
        let res = Darwin.poll(&pfd, 1, timeoutMs)
        guard res > 0 else { return -1 }
        return Darwin.accept(listenFd, nil, nil)
    }

    private static func readLine(fd: Int32) -> Data? {
        var raw = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = Darwin.read(fd, &chunk, chunk.count)
            if n < 0 {
                if errno == EINTR { continue }
                return nil
            }
            if n == 0 { break }
            raw.append(contentsOf: chunk[0..<n])
            if let nl = raw.firstIndex(of: 0x0A) {
                return Data(raw.prefix(upTo: nl))
            }
        }
        return raw.isEmpty ? nil : raw
    }

    private static func writeAll(fd: Int32, data: Data) {
        data.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.baseAddress else { return }
            var sent = 0
            while sent < data.count {
                let n = Darwin.write(fd, base.advanced(by: sent), data.count - sent)
                if n < 0 {
                    if errno == EINTR { continue }
                    return
                }
                if n == 0 { return }
                sent += n
            }
        }
    }
}

private func encodeStatusResponse(reqId: String, subscriptionsCount: Int = 2) -> Data {
    let payload: [String: Any] = [
        "id": reqId,
        "result": [
            "version": "0.1.0",
            "pid": 4242,
            "uptime_secs": 10,
            "demo_mode": false,
            "account_count": 1,
            "total_unread": 2,
            "smart_counts": [
                "unified_inbox": 2,
                "needs_reply": 0,
                "follow_up": 0,
                "snoozed": 0,
                "verification_codes": 0,
                "starred": 0,
                "scheduled": 0,
                "drafts": 0,
                "temp_mail": 0,
                "subscriptions": subscriptionsCount,
                "inbox_promotions": 0,
                "inbox_newsletters": subscriptionsCount,
            ],
        ],
    ]
    return (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
}

private func makeSubscriptionSender(
    addr: String,
    name: String? = "Sender",
    latestMessageId: String = "acct:INBOX:1",
    oneClick: Bool = true,
    unsubscribedAtTs: Int64? = nil
) -> SubscriptionSenderSummary {
    SubscriptionSenderSummary(
        senderAddr: addr,
        senderName: name,
        accountId: "acct",
        category: .newsletters,
        totalCount: 10,
        recent30dCount: 4,
        unreadCount: 2,
        readRatePct: 10,
        isInactive: true,
        latestMessageId: latestMessageId,
        latestSubject: "Weekly Update",
        latestDateTs: 1_735_276_900,
        unsubscribeUrl: "https://example.com/unsub",
        unsubscribeMailto: nil,
        unsubscribeOneClick: oneClick,
        unsubscribedAtTs: unsubscribedAtTs
    )
}

@MainActor
private func makeBulkTestStore(socketPath: String) async -> AppStore {
    setenv("PLUME_NO_HOTKEY", "1", 1)
    let store = AppStore()
    store.launchLanguageOverride = .en
    await store.client.updateConfig(.localSocket(path: socketPath))
    store.isConnected = true
    return store
}

@Suite("SubscriptionBulk Store Tests")
struct SubscriptionBulkStoreTests {
    @Test @MainActor func batchArchiveDeduplicatesTotalsAndHandlesPartialFailure() async throws {
        let encoder = JSONEncoder()
        let refreshedSubs = [makeSubscriptionSender(addr: "clean@example.com", name: "Clean Digest")]
        let server = try SubscriptionMockRpcServer(label: "archive-partial") { method, params, reqId in
            switch method {
            case "subscriptions.archive_sender":
                let addr = params["sender_addr"]?.stringValue ?? ""
                if addr.lowercased() == "fail@example.com" {
                    return (try? encoder.encode(BulkRpcError(
                        id: reqId,
                        error: BulkRpcErrorBody(code: 500, message: "archive failed")
                    ))) ?? Data()
                }
                let archived: UInt64 = addr.lowercased() == "news@example.com" ? 5 : 0
                let res = SubscriptionArchiveSenderResult(senderAddr: addr, archivedCount: archived)
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: res))) ?? Data()
            case "subscriptions.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: refreshedSubs))) ?? Data()
            case "status":
                return encodeStatusResponse(reqId: reqId, subscriptionsCount: refreshedSubs.count)
            case "accounts.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [AccountInfo]()))) ?? Data()
            case "folders.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [FolderInfo]()))) ?? Data()
            case "labels.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [MailLabel]()))) ?? Data()
            case "messages.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [MessageSummary]()))) ?? Data()
            default:
                return (try? encoder.encode(BulkRpcError(
                    id: reqId,
                    error: BulkRpcErrorBody(code: -1, message: "unexpected \(method)")
                ))) ?? Data()
            }
        }
        defer { server.stop() }

        let store = await makeBulkTestStore(socketPath: server.socketPath)
        let result = await store.batchArchiveSubscriptionSenders([
            "News@Example.COM",
            "  news@example.com ",
            "fail@example.com",
            "clean@example.com",
        ])

        #expect(result.processedCount == 2)
        #expect(result.failedCount == 1)
        #expect(result.archivedMessagesTotal == 5)
        #expect(store.isUnsubscribingSender == nil)
        #expect(store.subscriptions == refreshedSubs)
        #expect(server.calls(named: "subscriptions.archive_sender").count == 3)
        #expect(
            store.copiedToastLabel == SubscriptionBulkCleanupL10n.formatted(
                "subs_bulk.toast.batch_partial_failed",
                localeCode: "en",
                Int64(2),
                Int64(1)
            )
        )
    }

    @Test @MainActor func batchArchiveEmptyGuardAndSuccessToasts() async throws {
        let encoder = JSONEncoder()
        let server = try SubscriptionMockRpcServer(label: "archive-toasts") { method, params, reqId in
            switch method {
            case "subscriptions.archive_sender":
                let addr = params["sender_addr"]?.stringValue ?? ""
                let count: UInt64 = addr == "zero@example.com" ? 0 : 4
                let res = SubscriptionArchiveSenderResult(senderAddr: addr, archivedCount: count)
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: res))) ?? Data()
            case "subscriptions.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [SubscriptionSenderSummary]()))) ?? Data()
            case "status":
                return encodeStatusResponse(reqId: reqId, subscriptionsCount: 0)
            case "accounts.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [AccountInfo]()))) ?? Data()
            case "folders.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [FolderInfo]()))) ?? Data()
            case "labels.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [MailLabel]()))) ?? Data()
            case "messages.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [MessageSummary]()))) ?? Data()
            default:
                return Data()
            }
        }
        defer { server.stop() }

        let store = await makeBulkTestStore(socketPath: server.socketPath)

        // Empty/whitespace-only addresses short-circuit with zero RPCs
        let emptyResult = await store.batchArchiveSubscriptionSenders(["", "   "])
        #expect(emptyResult == SubscriptionBulkActionResult(processedCount: 0, failedCount: 0, archivedMessagesTotal: 0))
        #expect(server.calls(named: "subscriptions.archive_sender").isEmpty)

        // Zero-archived toast
        let zeroResult = await store.batchArchiveSubscriptionSenders(["zero@example.com"])
        #expect(zeroResult.processedCount == 1)
        #expect(zeroResult.archivedMessagesTotal == 0)
        #expect(
            store.copiedToastLabel == SubscriptionBulkCleanupL10n.formatted(
                "subs_bulk.toast.batch_archived_none",
                localeCode: "en",
                Int64(1)
            )
        )

        // Positive-archived toast
        let positiveResult = await store.batchArchiveSubscriptionSenders(["active@example.com"])
        #expect(positiveResult.processedCount == 1)
        #expect(positiveResult.archivedMessagesTotal == 4)
        #expect(
            store.copiedToastLabel == SubscriptionBulkCleanupL10n.formatted(
                "subs_bulk.toast.batch_archived",
                localeCode: "en",
                Int64(4),
                Int64(1)
            )
        )
    }

    @Test @MainActor func batchArchiveBlocksConcurrentReentrancyWhileInFlight() async throws {
        let encoder = JSONEncoder()
        let gate = BulkTestRpcGate()
        let server = try SubscriptionMockRpcServer(label: "archive-reentrancy") { method, params, reqId in
            switch method {
            case "subscriptions.archive_sender":
                gate.signalArrived()
                gate.waitRelease()
                let addr = params["sender_addr"]?.stringValue ?? ""
                let res = SubscriptionArchiveSenderResult(senderAddr: addr, archivedCount: 2)
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: res))) ?? Data()
            case "subscriptions.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [SubscriptionSenderSummary]()))) ?? Data()
            case "status":
                return encodeStatusResponse(reqId: reqId)
            case "accounts.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [AccountInfo]()))) ?? Data()
            case "folders.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [FolderInfo]()))) ?? Data()
            case "labels.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [MailLabel]()))) ?? Data()
            case "messages.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [MessageSummary]()))) ?? Data()
            default:
                return Data()
            }
        }
        defer {
            gate.signalRelease()
            server.stop()
        }

        let store = await makeBulkTestStore(socketPath: server.socketPath)
        let firstTask = Task { @MainActor in
            await store.batchArchiveSubscriptionSenders(["first@example.com"])
        }
        await gate.waitArrived()
        #expect(store.isUnsubscribingSender == "__bulk__")

        // Second concurrent call must exit immediately while `__bulk__` lock is held
        let rejected = await store.batchArchiveSubscriptionSenders(["second@example.com"])
        #expect(rejected == SubscriptionBulkActionResult(processedCount: 0, failedCount: 0, archivedMessagesTotal: 0))
        #expect(server.calls(named: "subscriptions.archive_sender").count == 1)

        gate.signalRelease()
        let firstResult = await firstTask.value
        #expect(firstResult.processedCount == 1)
        #expect(firstResult.archivedMessagesTotal == 2)
        #expect(store.isUnsubscribingSender == nil)
    }

    @Test @MainActor func batchUnsubscribeCountsSilentVsManualAndRefreshesSenderPreferences() async throws {
        let encoder = JSONEncoder()
        let updatedPrefs = [
            SenderPreference(senderAddr: "silent@example.com", unsubscribedAtTs: 1_735_300_111),
            SenderPreference(senderAddr: "manual@example.com", unsubscribedAtTs: 1_735_300_222),
        ]
        let server = try SubscriptionMockRpcServer(label: "unsub-batch") { method, params, reqId in
            switch method {
            case "subscriptions.unsubscribe":
                let addr = params["sender_addr"]?.stringValue ?? ""
                let archiveExisting = params["archive_existing"]?.boolValue ?? false
                if addr.lowercased() == "manual@example.com" {
                    let res = SubscriptionUnsubscribeResult(
                        status: "open_url",
                        senderAddr: addr,
                        targetUrl: "https://manual.example.com/optout",
                        targetMailto: nil,
                        archivedCount: archiveExisting ? 2 : 0,
                        unsubscribedAtTs: 1_735_300_222
                    )
                    return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: res))) ?? Data()
                }
                let res = SubscriptionUnsubscribeResult(
                    status: "unsubscribed_one_click",
                    senderAddr: addr,
                    targetUrl: "https://silent.example.com/unsub",
                    targetMailto: nil,
                    archivedCount: archiveExisting ? 3 : 0,
                    unsubscribedAtTs: 1_735_300_111
                )
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: res))) ?? Data()
            case "subscriptions.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [SubscriptionSenderSummary]()))) ?? Data()
            case "sender_prefs.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: updatedPrefs))) ?? Data()
            case "status":
                return encodeStatusResponse(reqId: reqId)
            case "accounts.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [AccountInfo]()))) ?? Data()
            case "folders.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [FolderInfo]()))) ?? Data()
            case "labels.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [MailLabel]()))) ?? Data()
            case "messages.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: [MessageSummary]()))) ?? Data()
            default:
                return Data()
            }
        }
        defer { server.stop() }

        let store = await makeBulkTestStore(socketPath: server.socketPath)
        let silentSender = makeSubscriptionSender(addr: "silent@example.com", latestMessageId: "acct:INBOX:10")
        let duplicateSilent = makeSubscriptionSender(addr: "SILENT@example.com", latestMessageId: "acct:INBOX:11")
        let manualSender = makeSubscriptionSender(addr: "manual@example.com", latestMessageId: "acct:INBOX:12", oneClick: false)

        let mixedResult = await store.batchUnsubscribeSubscriptionSenders(
            [silentSender, duplicateSilent, manualSender],
            archiveExisting: true
        )

        #expect(mixedResult.processedCount == 2)
        #expect(mixedResult.failedCount == 0)
        #expect(mixedResult.archivedMessagesTotal == 5)
        #expect(mixedResult.silentUnsubscribedCount == 1)
        #expect(mixedResult.manualActionCount == 1)
        #expect(store.isUnsubscribingSender == nil)
        #expect(store.senderPreferencesByAddress["silent@example.com"]?.unsubscribedAtTs == 1_735_300_111)
        #expect(store.senderPreferencesByAddress["manual@example.com"]?.unsubscribedAtTs == 1_735_300_222)
        #expect(
            store.copiedToastLabel == SubscriptionBulkCleanupL10n.formatted(
                "subs_bulk.toast.batch_unsubscribed_with_manual",
                localeCode: "en",
                Int64(2),
                Int64(1),
                Int64(5)
            )
        )

        let unsubCalls = server.calls(named: "subscriptions.unsubscribe")
        #expect(unsubCalls.count == 2)
        #expect(unsubCalls.allSatisfy { $0.params["archive_existing"]?.boolValue == true })
        #expect(unsubCalls[0].params["message_id"]?.stringValue == "acct:INBOX:10")

        // Silent-only batch with archiveExisting: false
        let silentOnlyResult = await store.batchUnsubscribeSubscriptionSenders(
            [silentSender],
            archiveExisting: false
        )
        #expect(silentOnlyResult.silentUnsubscribedCount == 1)
        #expect(silentOnlyResult.manualActionCount == 0)
        #expect(silentOnlyResult.archivedMessagesTotal == 0)
        #expect(
            store.copiedToastLabel == SubscriptionBulkCleanupL10n.formatted(
                "subs_bulk.toast.batch_unsubscribed",
                localeCode: "en",
                Int64(1),
                Int64(0)
            )
        )
    }

    @Test @MainActor func createAutoArchiveRuleCreatesOnceAndDeduplicatesExistingRule() async throws {
        let encoder = JSONEncoder()
        final class RulesBox: @unchecked Sendable {
            private let lock = NSLock()
            var rules: [MailRule] = []
            func get() -> [MailRule] {
                lock.lock()
                defer { lock.unlock() }
                return rules
            }
            func add(_ rule: MailRule) {
                lock.lock()
                rules.append(rule)
                lock.unlock()
            }
        }
        let rulesBox = RulesBox()
        let sender = makeSubscriptionSender(addr: "digest@news.example", name: "Daily Digest")

        let server = try SubscriptionMockRpcServer(label: "auto-archive-rule") { method, _, reqId in
            switch method {
            case "rules.list":
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: rulesBox.get()))) ?? Data()
            case "rules.upsert":
                let created = MailRule(
                    id: "rule-1",
                    name: "Auto-archive: Daily Digest",
                    enabled: true,
                    accountId: "acct",
                    matchMode: .all,
                    conditions: [RuleCondition(field: .from, op: .contains, value: "digest@news.example")],
                    actions: [RuleAction(kind: .archive), RuleAction(kind: .markRead)],
                    stopProcessing: false,
                    priority: 10
                )
                rulesBox.add(created)
                return (try? encoder.encode(BulkRpcSuccess(id: reqId, result: created))) ?? Data()
            default:
                return (try? encoder.encode(BulkRpcError(
                    id: reqId,
                    error: BulkRpcErrorBody(code: -1, message: "unexpected \(method)")
                ))) ?? Data()
            }
        }
        defer { server.stop() }

        let store = await makeBulkTestStore(socketPath: server.socketPath)
        #expect(store.hasAutoArchiveRuleForSubscriptionSender(sender) == false)

        await store.createAutoArchiveRuleForSubscriptionSender(sender)
        #expect(server.calls(named: "rules.upsert").count == 1)
        #expect(store.mailRules.count == 1)
        #expect(store.hasAutoArchiveRuleForSubscriptionSender(sender) == true)
        #expect(
            store.copiedToastLabel == SubscriptionBulkCleanupL10n.formatted(
                "subs_bulk.toast.rule_created",
                localeCode: "en",
                sender.displayName
            )
        )

        // Second call detects existing rule and skips RPC upsert
        await store.createAutoArchiveRuleForSubscriptionSender(sender)
        #expect(server.calls(named: "rules.upsert").count == 1)
        #expect(
            store.copiedToastLabel == SubscriptionBulkCleanupL10n.formatted(
                "subs_bulk.toast.rule_already_exists",
                localeCode: "en",
                sender.displayName
            )
        )
    }
}
