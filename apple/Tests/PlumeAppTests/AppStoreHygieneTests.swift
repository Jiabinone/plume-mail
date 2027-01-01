import Darwin
import Foundation
import Testing
import PlumeModels
@testable import PlumeAppCore
import PlumeTriageKit
import PlumeClient
@testable import PlumeApp

@MainActor
private func triggerOfflineSyncAndReturnWeakStore() async -> WeakBox<AppStore> {
    let store = await makeTestStore(socketPath: "/tmp/plume-nonexistent-\(UUID().uuidString).sock")
    store.isConnected = false
    await store.syncAllAccounts()
    #expect(store.syncActivity != nil)
    return WeakBox(store)
}

private final class WeakBox<T: AnyObject>: @unchecked Sendable {
    weak var value: T?
    init(_ value: T) { self.value = value }
}

private final class RpcGate: @unchecked Sendable {
    private let cond = NSCondition()
    private var arrivedCount = 0
    private var released = false

    func signalArrived() {
        cond.lock()
        arrivedCount += 1
        cond.broadcast()
        cond.unlock()
    }

    func waitArrived(count: Int = 1, timeout: TimeInterval = 2.0) async {
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let deadline = Date().addingTimeInterval(timeout)
                self.cond.lock()
                while self.arrivedCount < count && Date() < deadline {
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

private func makeHygieneTestSocketPath(_ label: String) -> String {
    "/tmp/plume-hygiene-\(label)-\(UUID().uuidString.prefix(8)).sock"
}

private func bindHygieneUnixSocket(at path: String) throws -> Int32 {
    unlink(path)
    let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else {
        throw PlumeClientError.connectionFailed("socket() failed: errno \(errno)")
    }
    var noSigPipe: Int32 = 1
    _ = Darwin.setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(path.utf8)
    withUnsafeMutableBytes(of: &addr.sun_path) { buf in
        for (i, b) in pathBytes.enumerated() {
            buf[i] = b
        }
        buf[pathBytes.count] = 0
    }
    let addrLen = socklen_t(MemoryLayout<sockaddr_un>.size)
    let bindRes = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.bind(fd, sa, addrLen)
        }
    }
    guard bindRes == 0 else {
        let err = errno
        Darwin.close(fd)
        throw PlumeClientError.connectionFailed("bind() failed: errno \(err)")
    }
    guard Darwin.listen(fd, 16) == 0 else {
        let err = errno
        Darwin.close(fd)
        throw PlumeClientError.connectionFailed("listen() failed: errno \(err)")
    }
    return fd
}

private func acceptHygieneConnection(listenFd: Int32, timeoutMs: Int32 = 5_000) -> Int32 {
    let deadline = Date().addingTimeInterval(Double(timeoutMs) / 1000.0)
    var pfd = pollfd(fd: listenFd, events: Int16(POLLIN), revents: 0)
    while true {
        let remaining = Int32(max(1, Int((deadline.timeIntervalSinceNow * 1000.0).rounded(.up))))
        let res = Darwin.poll(&pfd, 1, remaining)
        if res < 0 {
            if errno == EINTR && deadline.timeIntervalSinceNow > 0 { continue }
            return -1
        }
        if res == 0 { return -1 }
        return Darwin.accept(listenFd, nil, nil)
    }
}

private func writeAllHygieneBytes(fd: Int32, data: Data) {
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

private func readLineHygieneBytes(fd: Int32) -> Data? {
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

private struct RpcRequestEnvelope: Decodable {
    let id: String
    let method: String
    let params: [String: AnyCodableValue]?
}

private enum AnyCodableValue: Decodable {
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

private struct RpcSuccessEnvelope<T: Encodable>: Encodable {
    let id: String
    let result: T
}

private struct TestRpcError: Encodable {
    let code: Int
    let message: String
}

private struct RpcErrorEnvelope: Encodable {
    let id: String
    let error: TestRpcError
}

private func makeSummary(id: String, threadId: String, subject: String) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "acct-1",
        folderPath: "INBOX",
        uid: 1,
        messageIdHeader: "<\(id)@example.com>",
        threadId: threadId,
        subject: subject,
        from: EmailAddress(name: "Sender", address: "sender@example.com"),
        to: [EmailAddress(name: "Me", address: "me@example.com")],
        dateTs: 1_767_000_000,
        snippet: subject,
        isRead: true,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false
    )
}

private func makeDetail(id: String, threadId: String, body: String, remoteAllowed: Bool) -> MessageDetail {
    MessageDetail(
        summary: makeSummary(id: id, threadId: threadId, subject: "Subject \(id)"),
        cc: [],
        textBody: body,
        remoteAllowed: remoteAllowed
    )
}

private final class ConcurrentRpcServer: @unchecked Sendable {
    let socketPath: String
    private let listenFd: Int32
    private let thread: Thread

    init(
        label: String,
        eventPayloads: [Data] = [],
        handler: @escaping @Sendable (_ method: String, _ params: [String: AnyCodableValue], _ reqId: String) -> Data
    ) throws {
        self.socketPath = makeHygieneTestSocketPath(label)
        self.listenFd = try bindHygieneUnixSocket(at: socketPath)

        let lfd = self.listenFd
        let box = StopBox()
        self.stopBox = box
        self.thread = Thread {
            while !box.isStopped {
                let conn = acceptHygieneConnection(listenFd: lfd, timeoutMs: 10)
                guard conn >= 0 else { continue }
                Thread.detachNewThread {
                    defer { Darwin.close(conn) }
                    guard let reqData = readLineHygieneBytes(fd: conn),
                          let req = try? JSONDecoder().decode(RpcRequestEnvelope.self, from: reqData) else {
                        return
                    }
                    if req.method == "events.subscribe" {
                        let ack = Data("{\"id\":\"\(req.id)\",\"result\":{\"subscribed\":true}}\n".utf8)
                        writeAllHygieneBytes(fd: conn, data: ack)
                        for var payload in eventPayloads {
                            payload.append(0x0A)
                            writeAllHygieneBytes(fd: conn, data: payload)
                        }
                        while !box.isStopped {
                            Thread.sleep(forTimeInterval: 0.005)
                        }
                        return
                    }
                    var resp = handler(req.method, req.params ?? [:], req.id)
                    resp.append(0x0A)
                    writeAllHygieneBytes(fd: conn, data: resp)
                }
            }
        }
        self.thread.start()
    }

    private let stopBox: StopBox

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

    func stop() {
        stopBox.stop()
        Darwin.close(listenFd)
        unlink(socketPath)
    }
}

@MainActor
private func makeTestStore(socketPath: String) async -> AppStore {
    setenv("PLUME_NO_HOTKEY", "1", 1)
    let store = AppStore()
    await store.client.updateConfig(.localSocket(path: socketPath))
    store.isConnected = true
    store.markAsReadDelay = .manual
    return store
}

@Suite("AppStore Hygiene Tests")
struct AppStoreHygieneTests {
    @Test @MainActor func loadMessageDetailDiscardsStaleSuccessOnRapidSameMessageReload() async throws {
        let encoder = JSONEncoder()
        let staleGate = RpcGate()
        let server = try ConcurrentRpcServer(label: "stale-same-id") { method, params, reqId in
            let msgId = params["message_id"]?.stringValue ?? ""
            let allowRemote = params["allow_remote"]?.boolValue ?? false
            switch method {
            case "messages.read":
                if !allowRemote {
                    staleGate.signalArrived()
                    staleGate.waitRelease()
                    let detail = makeDetail(id: msgId, threadId: "t-\(msgId)", body: "stale-local-body", remoteAllowed: false)
                    return (try? encoder.encode(RpcSuccessEnvelope(id: reqId, result: detail))) ?? Data()
                } else {
                    let detail = makeDetail(id: msgId, threadId: "t-\(msgId)", body: "fresh-remote-body", remoteAllowed: true)
                    return (try? encoder.encode(RpcSuccessEnvelope(id: reqId, result: detail))) ?? Data()
                }
            case "messages.thread":
                let tag = allowRemote ? "fresh" : "stale"
                let thread = [makeSummary(id: "\(msgId)-\(tag)", threadId: "t-\(msgId)", subject: tag)]
                return (try? encoder.encode(RpcSuccessEnvelope(id: reqId, result: thread))) ?? Data()
            default:
                return (try? encoder.encode(RpcErrorEnvelope(id: reqId, error: TestRpcError(code: -1, message: "unexpected \(method)")))) ?? Data()
            }
        }
        defer {
            staleGate.signalRelease()
            server.stop()
        }

        let store = await makeTestStore(socketPath: server.socketPath)
        store.selectSingleMessage("msg-1")

        let staleTask = Task { @MainActor in
            await store.loadMessageDetail(id: "msg-1", allowRemote: false)
        }
        await staleGate.waitArrived()

        // User rapidly triggers a newer detail load for the same message with allowRemote: true.
        let freshTask = Task { @MainActor in
            await store.loadMessageDetail(id: "msg-1", allowRemote: true)
        }

        await freshTask.value
        staleGate.signalRelease()
        await staleTask.value

        #expect(store.selectedDetail?.summary.id == "msg-1")
        #expect(store.selectedDetail?.textBody == "fresh-remote-body")
        #expect(store.selectedDetail?.remoteAllowed == true)
    }

    @Test @MainActor func loadMessageDetailDiscardsStaleErrorAcrossRapidNavigation() async throws {
        let encoder = JSONEncoder()
        let staleGate = RpcGate()
        let server = try ConcurrentRpcServer(label: "stale-error") { method, params, reqId in
            let msgId = params["message_id"]?.stringValue ?? ""
            switch method {
            case "messages.read":
                if msgId == "msg-slow-fail" {
                    staleGate.signalArrived()
                    staleGate.waitRelease()
                    return (try? encoder.encode(RpcErrorEnvelope(id: reqId, error: TestRpcError(code: 500, message: "stale failure from earlier message")))) ?? Data()
                } else {
                    let detail = makeDetail(id: msgId, threadId: "t-\(msgId)", body: "ok-body-\(msgId)", remoteAllowed: false)
                    return (try? encoder.encode(RpcSuccessEnvelope(id: reqId, result: detail))) ?? Data()
                }
            case "messages.thread":
                let thread = [makeSummary(id: msgId, threadId: "t-\(msgId)", subject: "Subject \(msgId)")]
                return (try? encoder.encode(RpcSuccessEnvelope(id: reqId, result: thread))) ?? Data()
            default:
                return (try? encoder.encode(RpcErrorEnvelope(id: reqId, error: TestRpcError(code: -1, message: "unexpected \(method)")))) ?? Data()
            }
        }
        defer {
            staleGate.signalRelease()
            server.stop()
        }

        let store = await makeTestStore(socketPath: server.socketPath)
        store.selectSingleMessage("msg-slow-fail")

        let staleFailingTask = Task { @MainActor in
            await store.loadMessageDetail(id: "msg-slow-fail", allowRemote: false)
        }
        await staleGate.waitArrived()

        // Rapidly press `j` to move to the next message before the earlier read fails.
        store.selectSingleMessage("msg-fast-ok")
        await store.loadMessageDetail(id: "msg-fast-ok", allowRemote: false)
        staleGate.signalRelease()
        await staleFailingTask.value

        #expect(store.selectedMessageId == "msg-fast-ok")
        #expect(store.selectedDetail?.summary.id == "msg-fast-ok")
        #expect(store.selectedDetail?.textBody == "ok-body-msg-fast-ok")
        #expect(store.statusError == nil)
        #expect(store.actionError == nil)
    }

    @Test @MainActor func loadMessageDetailDiscardsStaleThreadWhenSuperseded() async throws {
        let encoder = JSONEncoder()
        let staleGate = RpcGate()
        let server = try ConcurrentRpcServer(label: "stale-thread") { method, params, reqId in
            let msgId = params["message_id"]?.stringValue ?? ""
            switch method {
            case "messages.read":
                let detail = makeDetail(id: msgId, threadId: "t-\(msgId)", body: "body-\(msgId)", remoteAllowed: false)
                return (try? encoder.encode(RpcSuccessEnvelope(id: reqId, result: detail))) ?? Data()
            case "messages.thread":
                if msgId == "msg-1" {
                    staleGate.signalArrived()
                    staleGate.waitRelease()
                    let staleThread = [makeSummary(id: "stale-thread-item", threadId: "t-msg-1", subject: "Stale")]
                    return (try? encoder.encode(RpcSuccessEnvelope(id: reqId, result: staleThread))) ?? Data()
                } else {
                    let freshThread = [makeSummary(id: "fresh-thread-item", threadId: "t-msg-2", subject: "Fresh")]
                    return (try? encoder.encode(RpcSuccessEnvelope(id: reqId, result: freshThread))) ?? Data()
                }
            default:
                return (try? encoder.encode(RpcErrorEnvelope(id: reqId, error: TestRpcError(code: -1, message: "unexpected \(method)")))) ?? Data()
            }
        }
        defer {
            staleGate.signalRelease()
            server.stop()
        }

        let store = await makeTestStore(socketPath: server.socketPath)
        store.selectSingleMessage("msg-1")

        let staleTask = Task { @MainActor in
            await store.loadMessageDetail(id: "msg-1", allowRemote: false)
        }
        await staleGate.waitArrived()

        store.selectSingleMessage("msg-2")
        await store.loadMessageDetail(id: "msg-2", allowRemote: false)
        staleGate.signalRelease()
        await staleTask.value

        #expect(store.selectedMessageId == "msg-2")
        #expect(store.threadMessages.map(\.id) == ["fresh-thread-item"])
    }

    @Test @MainActor func scheduleSyncActivityDismissDoesNotStronglyRetainAppStore() async throws {
        let weakBox = await triggerOfflineSyncAndReturnWeakStore()

        // Allow cooperative main-actor cleanup to settle; weakBox.value must not be retained by the 5s timer task.
        await Task.yield()
        try await Task.sleep(for: .milliseconds(5))
        #expect(weakBox.value == nil)
    }

    @Test @MainActor func disconnectAndConnectionResetCancelPendingTransientTimerTasks() async throws {
        let store = await makeTestStore(socketPath: "/tmp/plume-nonexistent-\(UUID().uuidString).sock")
        store.showError("Temporary banner error")
        #expect(store.actionError == "Temporary banner error")
        #expect(store.hasActiveTransientTimerTasks)

        // Failed refreshAll() simulates daemon disconnect and must cancel transient timer tasks cleanly.
        await store.refreshAll()
        #expect(store.isConnected == false)
        #expect(!store.hasActiveTransientTimerTasks)

        // Explicit disconnect/reset must also cancel pending transient timer tasks and clear connection state.
        store.isConnected = true
        store.showActionToast("Saved")
        #expect(store.hasActiveTransientTimerTasks)
        store.disconnect()
        #expect(store.isConnected == false)
        #expect(!store.hasActiveTransientTimerTasks)
    }

    @Test @MainActor func refreshAllRestartsEventLoopAfterDisconnectAndRecovery() async throws {
        let store = await makeTestStore(socketPath: "/tmp/plume-nonexistent-\(UUID().uuidString).sock")
        defer { store.disconnect() }

        // 1. Trigger a failed refreshAll() so disconnect() cancels eventTask and marks offline.
        await store.refreshAll()
        #expect(store.isConnected == false)
        #expect(!store.hasActiveEventLoop)

        // 2. Stand up a live local Unix socket server that serves refreshAll() RPCs and pushes a counts_updated event.
        let encoder = JSONEncoder()
        let eventJson = Data(#"{"type":"counts_updated","total_unread":42,"smart_counts":{"unified_inbox":42,"needs_reply":0,"follow_up":0,"snoozed":0,"verification_codes":0,"starred":0,"scheduled":0,"drafts":0,"temp_mail":0,"subscriptions":0,"attachments":0,"inbox_primary":42,"inbox_vip":0,"inbox_updates":0,"inbox_promotions":0}}"#.utf8)
        let server = try ConcurrentRpcServer(label: "event-loop-recovery", eventPayloads: [eventJson]) { method, _, reqId in
            switch method {
            case "status":
                return Data("{\"id\":\"\(reqId)\",\"result\":{\"version\":\"0.1.0-test\",\"pid\":1,\"uptime_secs\":10,\"demo_mode\":false,\"socket_path\":null,\"http_listen\":null,\"account_count\":0,\"total_unread\":1,\"smart_counts\":{\"unified_inbox\":1,\"needs_reply\":0,\"follow_up\":0,\"snoozed\":0,\"verification_codes\":0,\"starred\":0,\"scheduled\":0,\"drafts\":0,\"temp_mail\":0,\"subscriptions\":0,\"attachments\":0,\"inbox_primary\":1,\"inbox_vip\":0,\"inbox_updates\":0,\"inbox_promotions\":0}}}".utf8)
            case "get_settings":
                return (try? encoder.encode(RpcSuccessEnvelope(id: reqId, result: AppSettings()))) ?? Data()
            case "offline_queue.list":
                return Data("{\"id\":\"\(reqId)\",\"result\":{\"pending_count\":0,\"failed_count\":0,\"items\":[]}}".utf8)
            case "accounts.list", "folders.list", "accounts.presets", "otp.list",
                 "privacy.list_trusted", "sender_prefs.list", "rules.list",
                 "saved_searches.list", "templates.list", "labels.list",
                 "tempmail.list", "outbox.list", "messages.list":
                return Data("{\"id\":\"\(reqId)\",\"result\":[]}".utf8)
            default:
                return (try? encoder.encode(RpcErrorEnvelope(id: reqId, error: TestRpcError(code: -1, message: "unexpected \(method)")))) ?? Data()
            }
        }
        defer { server.stop() }

        // 3. Switch to the live socket and call refreshAll(); connection and event loop must both recover.
        await store.client.updateConfig(.localSocket(path: server.socketPath))
        await store.refreshAll()
        #expect(store.isConnected == true)
        #expect(store.hasActiveEventLoop == true)

        // 4. Wait for the pushed DaemonEvent.countsUpdated(totalUnread: 42) to arrive via the restarted event loop.
        let deadline = Date().addingTimeInterval(2.0)
        while store.totalUnread != 42 && Date() < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(store.totalUnread == 42)
    }

    @Test @MainActor func transientTimerHandlesClearOnCancellationAndNaturalCompletion() async throws {
        // Part A: Cancelling syncDismissTask via handleEvent clears syncDismissTask to nil.
        let offlineStore = await makeTestStore(socketPath: "/tmp/plume-nonexistent-\(UUID().uuidString).sock")
        defer { offlineStore.disconnect() }
        offlineStore.isConnected = false
        await offlineStore.syncAllAccounts()
        #expect(offlineStore.hasActiveTransientTimerTasks)

        offlineStore.handleEvent(.accountStateChanged(accountId: "acct-1", state: .syncing, error: nil))
        #expect(!offlineStore.hasActiveTransientTimerTasks)

        // Re-arm syncDismissTask and cancel via syncProgress event for an actively syncing account.
        offlineStore.isConnected = false
        offlineStore.syncingAccountIds.removeAll()
        offlineStore.syncActivity = nil
        await offlineStore.syncAllAccounts()
        #expect(offlineStore.hasActiveTransientTimerTasks)

        offlineStore.syncingAccountIds.insert("acct-1")
        offlineStore.handleEvent(.syncProgress(
            accountId: "acct-1",
            folder: "INBOX",
            synced: 1,
            folderDisplayName: "Inbox",
            completedFolders: 0,
            totalFolders: 1,
            phase: "syncing_folder"
        ))
        #expect(!offlineStore.hasActiveTransientTimerTasks)

        // Part B: Natural completion of autoSummarizeTask clears its handle so hasActiveTransientTimerTasks returns to false.
        let encoder = JSONEncoder()
        let server = try ConcurrentRpcServer(label: "auto-summarize-clear") { method, params, reqId in
            let msgId = params["message_id"]?.stringValue ?? "msg-sum"
            switch method {
            case "messages.read":
                let detail = makeDetail(id: msgId, threadId: "t-\(msgId)", body: "Short body for summary", remoteAllowed: false)
                return (try? encoder.encode(RpcSuccessEnvelope(id: reqId, result: detail))) ?? Data()
            case "messages.thread":
                let thread = [makeSummary(id: msgId, threadId: "t-\(msgId)", subject: "Subject \(msgId)")]
                return (try? encoder.encode(RpcSuccessEnvelope(id: reqId, result: thread))) ?? Data()
            case "ai.summarize":
                let res = AiSummaryResult(tldr: "Quick summary", bulletPoints: ["Point 1"])
                return (try? encoder.encode(RpcSuccessEnvelope(id: reqId, result: res))) ?? Data()
            default:
                return (try? encoder.encode(RpcErrorEnvelope(id: reqId, error: TestRpcError(code: -1, message: "unexpected \(method)")))) ?? Data()
            }
        }
        defer { server.stop() }

        let store = await makeTestStore(socketPath: server.socketPath)
        defer { store.disconnect() }
        store.autoSummarizeDelayNanoseconds = 5_000_000
        store.settings.ai.enabled = true
        store.settings.ai.autoSummarize = true
        store.selectSingleMessage("msg-sum")
        await store.loadMessageDetail(id: "msg-sum", allowRemote: false)
        #expect(store.hasActiveTransientTimerTasks)

        let deadline = Date().addingTimeInterval(2.0)
        while store.hasActiveTransientTimerTasks && Date() < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(!store.hasActiveTransientTimerTasks)
    }

    @Test @MainActor func plumeMotionAdaptsAnimationsUnderReduceMotion() {
        #expect(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: true) == PlumeMotion.reducedMotionCrossfade)
        #expect(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: true) == PlumeMotion.reducedMotionCrossfade)
        #expect(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: false) == PlumeMotion.snappy)
        #expect(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: false) == PlumeMotion.standard)

        var mutatedUnderReduceMotion = false
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: true) {
            mutatedUnderReduceMotion = true
        }
        #expect(mutatedUnderReduceMotion)

        var mutatedKeyboard = false
        PlumeMotion.perform(PlumeMotion.keyboard, reduceMotion: false) {
            mutatedKeyboard = true
        }
        #expect(mutatedKeyboard)
    }

    @Test func appStoreHasZeroRawWithAnimationCallsAndUsesWeakSyncDismissTask() throws {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let stateDir = testFileURL
            .deletingLastPathComponent() // PlumeAppTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // apple
            .appendingPathComponent("Sources/PlumeAppCore/State", isDirectory: true)
        let files = try FileManager.default.contentsOfDirectory(
            at: stateDir,
            includingPropertiesForKeys: nil
        )
        .filter { $0.lastPathComponent.hasPrefix("AppStore") && $0.lastPathComponent.hasSuffix(".swift") }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
        let source = try files
            .map { try String(contentsOf: $0, encoding: .utf8) }
            .joined(separator: "\n")

        #expect(!source.contains("withAnimation("))
        #expect(source.contains("PlumeMotion.perform("))
        #expect(source.contains("loadMessageDetailGeneration"))
        #expect(source.contains("offlineQueueGeneration"))
        #expect(source.contains("syncDismissTask = Task { [weak self]"))
    }

    @Test @MainActor func offlineQueueGenerationDiscardsStaleListAndDisconnectClearsState() async throws {
        let encoder = JSONEncoder()
        let listGate = RpcGate()
        let server = try ConcurrentRpcServer(label: "offline-q-gen") { method, _, reqId in
            switch method {
            case "offline_queue.list":
                listGate.signalArrived()
                listGate.waitRelease()
                return Data("{\"id\":\"\(reqId)\",\"result\":{\"pending_count\":1,\"failed_count\":0,\"items\":[{\"id\":\"stale-mut\",\"account_id\":\"acct-1\",\"message_id\":\"acct-1:INBOX:1\",\"folder_path\":\"INBOX\",\"uid\":1,\"subject\":\"Stale\",\"kind\":\"set_flags\",\"payload\":{\"type\":\"set_flags\",\"read\":true,\"starred\":null},\"status\":\"pending\",\"attempts\":0,\"max_attempts\":5,\"next_retry_ts\":1767000100,\"last_error\":null,\"created_at_ts\":1767000000,\"updated_at_ts\":1767000000}]}}".utf8)
            default:
                return (try? encoder.encode(RpcErrorEnvelope(id: reqId, error: TestRpcError(code: -1, message: "unexpected \(method)")))) ?? Data()
            }
        }
        defer {
            listGate.signalRelease()
            server.stop()
        }

        let store = await makeTestStore(socketPath: server.socketPath)
        let staleRefresh = Task { @MainActor in
            await store.refreshOfflineQueue()
        }
        await listGate.waitArrived()

        // Newer event arrives while slow list RPC is in flight
        store.handleEvent(.offlineQueueUpdated(.empty))
        listGate.signalRelease()
        await staleRefresh.value

        // Stale list response must be discarded
        #expect(store.offlineQueue.totalCount == 0)

        // Disconnect must clear diagnostics, offlineQueue, and triage undo state
        let snap = TriageUndoItemSnapshot(
            messageId: "m1",
            accountId: "acct-1",
            previousFolder: "INBOX",
            wasRead: false,
            wasStarred: false,
            wasMuted: false
        )
        let entry = TriageUndoEntry(kind: .archive, items: [snap])
        store.triageUndoStack.push(entry)
        store.activeTriageUndoEntry = entry
        store.offlineQueue = OfflineQueueSnapshot(items: [], pendingCount: 1, failedCount: 0, totalCount: 1)
        store.disconnect()

        #expect(store.offlineQueue == .empty)
        #expect(store.syncHealthReport == nil)
        #expect(store.storageBreakdown == nil)
        #expect(store.triageUndoStack.isEmpty)
        #expect(store.activeTriageUndoEntry == nil)
    }

    @Test @MainActor func deleteAccountPrunesTriageUndoEntriesForRemovedAccount() async throws {
        let server = try ConcurrentRpcServer(label: "delete-acct-undo") { method, _, reqId in
            switch method {
            case "accounts.delete":
                return Data("{\"id\":\"\(reqId)\",\"result\":{\"deleted\":true}}".utf8)
            case "accounts.list", "folders.list", "messages.list":
                return Data("{\"id\":\"\(reqId)\",\"result\":[]}".utf8)
            case "status":
                return Data("{\"id\":\"\(reqId)\",\"result\":{\"version\":\"0.1.0-test\",\"pid\":1,\"uptime_secs\":10,\"demo_mode\":false,\"socket_path\":null,\"http_listen\":null,\"account_count\":0,\"total_unread\":0,\"smart_counts\":{\"unified_inbox\":0,\"needs_reply\":0,\"follow_up\":0,\"snoozed\":0,\"verification_codes\":0,\"starred\":0,\"scheduled\":0,\"drafts\":0,\"temp_mail\":0,\"subscriptions\":0,\"attachments\":0,\"inbox_primary\":0,\"inbox_vip\":0,\"inbox_updates\":0,\"inbox_promotions\":0}}}".utf8)
            default:
                return Data("{\"id\":\"\(reqId)\",\"result\":{}}".utf8)
            }
        }
        defer { server.stop() }

        let store = await makeTestStore(socketPath: server.socketPath)
        defer { store.disconnect() }

        let removedSnap = TriageUndoItemSnapshot(messageId: "m-del", accountId: "acct-del", previousFolder: "INBOX", wasRead: false, wasStarred: false, wasMuted: false)
        let keptSnap = TriageUndoItemSnapshot(messageId: "m-keep", accountId: "acct-keep", previousFolder: "INBOX", wasRead: false, wasStarred: false, wasMuted: false)

        let removedOnly = TriageUndoEntry(kind: .archive, items: [removedSnap])
        let mixed = TriageUndoEntry(kind: .archive, items: [removedSnap, keptSnap])
        store.triageUndoStack.push(removedOnly)
        store.triageUndoStack.push(mixed)
        store.activeTriageUndoEntry = removedOnly

        let ok = await store.deleteAccount(id: "acct-del")
        #expect(ok == true)
        #expect(store.triageUndoStack.count == 1)
        #expect(store.triageUndoStack.peek?.items.map(\.accountId) == ["acct-keep"])
        #expect(store.activeTriageUndoEntry == nil)
    }

    @Test @MainActor func disconnectDuringInFlightDiagnosticsDiscardsStaleSuccessAndErrors() async throws {
        let okGate = RpcGate()
        let successServer = try ConcurrentRpcServer(label: "diag-disc-ok") { method, _, reqId in
            okGate.signalArrived()
            okGate.waitRelease()
            switch method {
            case "sync.health":
                return Data("{\"id\":\"\(reqId)\",\"result\":{\"accounts\":[],\"total_accounts\":0,\"healthy_count\":0,\"degraded_count\":0,\"error_count\":0}}".utf8)
            case "storage.stats":
                return Data("{\"id\":\"\(reqId)\",\"result\":{\"db_bytes\":1024,\"attachment_cache_bytes\":0,\"ai_cache_bytes\":0,\"total_bytes\":1024,\"accounts\":[]}}".utf8)
            case "offline_queue.list":
                return Data("{\"id\":\"\(reqId)\",\"result\":{\"pending_count\":1,\"failed_count\":0,\"items\":[{\"id\":\"m-diag\",\"account_id\":\"acct-1\",\"message_id\":\"acct-1:INBOX:1\",\"folder_path\":\"INBOX\",\"uid\":1,\"subject\":\"Stale\",\"kind\":\"set_flags\",\"payload\":{\"type\":\"set_flags\",\"read\":true,\"starred\":null},\"status\":\"pending\",\"attempts\":0,\"max_attempts\":5,\"next_retry_ts\":1767000100,\"last_error\":null,\"created_at_ts\":1767000000,\"updated_at_ts\":1767000000}]}}".utf8)
            default:
                return Data("{\"id\":\"\(reqId)\",\"result\":{}}".utf8)
            }
        }
        defer {
            okGate.signalRelease()
            successServer.stop()
        }

        let store = await makeTestStore(socketPath: successServer.socketPath)
        let okTask = Task { @MainActor in
            await store.refreshDiagnostics()
        }
        await okGate.waitArrived()
        store.disconnect()
        okGate.signalRelease()
        await okTask.value

        #expect(store.syncHealthReport == nil)
        #expect(store.storageBreakdown == nil)
        #expect(store.diagnosticsError == nil)
        #expect(store.offlineQueue == .empty)
        #expect(store.offlineQueueError == nil)

        let encoder = JSONEncoder()
        let errGate = RpcGate()
        let errorServer = try ConcurrentRpcServer(label: "diag-disc-err") { method, _, reqId in
            errGate.signalArrived()
            errGate.waitRelease()
            return (try? encoder.encode(RpcErrorEnvelope(id: reqId, error: TestRpcError(code: -32000, message: "boom \(method)")))) ?? Data()
        }
        defer {
            errGate.signalRelease()
            errorServer.stop()
        }

        let errStore = await makeTestStore(socketPath: errorServer.socketPath)
        let errTask = Task { @MainActor in
            await errStore.refreshDiagnostics()
        }
        await errGate.waitArrived()
        errStore.disconnect()
        errGate.signalRelease()
        await errTask.value

        #expect(errStore.syncHealthReport == nil)
        #expect(errStore.storageBreakdown == nil)
        #expect(errStore.diagnosticsError == nil)
        #expect(errStore.offlineQueue == .empty)
        #expect(errStore.offlineQueueError == nil)
    }

    @Test @MainActor func disconnectDuringInFlightOfflineQueueMutationsDiscardsStaleState() async throws {
        let staleSnapshotJSON = "{\"pending_count\":1,\"failed_count\":0,\"items\":[{\"id\":\"mut-stale\",\"account_id\":\"acct-1\",\"message_id\":\"acct-1:INBOX:2\",\"folder_path\":\"INBOX\",\"uid\":2,\"subject\":\"Stale Mut\",\"kind\":\"set_flags\",\"payload\":{\"type\":\"set_flags\",\"read\":true,\"starred\":null},\"status\":\"pending\",\"attempts\":1,\"max_attempts\":5,\"next_retry_ts\":1767000100,\"last_error\":null,\"created_at_ts\":1767000000,\"updated_at_ts\":1767000000}]}"

        // Retry single item + disconnect while in flight
        let g1 = RpcGate()
        let s1 = try ConcurrentRpcServer(label: "oq-mut-disc-ok-1") { _, _, reqId in
            g1.signalArrived()
            g1.waitRelease()
            return Data("{\"id\":\"\(reqId)\",\"result\":\(staleSnapshotJSON)}".utf8)
        }
        defer { g1.signalRelease(); s1.stop() }
        let store1 = await makeTestStore(socketPath: s1.socketPath)
        let retryOneTask = Task { @MainActor in
            await store1.retryOfflineMutations(id: "mut-1")
        }
        await g1.waitArrived()
        store1.disconnect()
        g1.signalRelease()
        await retryOneTask.value
        #expect(store1.offlineQueue == .empty)
        #expect(store1.offlineQueueError == nil)

        // Retry all + disconnect while in flight
        let g2 = RpcGate()
        let s2 = try ConcurrentRpcServer(label: "oq-mut-disc-ok-2") { _, _, reqId in
            g2.signalArrived()
            g2.waitRelease()
            return Data("{\"id\":\"\(reqId)\",\"result\":\(staleSnapshotJSON)}".utf8)
        }
        defer { g2.signalRelease(); s2.stop() }
        let store2 = await makeTestStore(socketPath: s2.socketPath)
        let retryAllTask = Task { @MainActor in
            await store2.retryOfflineMutations(id: nil)
        }
        await g2.waitArrived()
        store2.disconnect()
        g2.signalRelease()
        await retryAllTask.value
        #expect(store2.offlineQueue == .empty)
        #expect(store2.offlineQueueError == nil)

        // Discard + disconnect while in flight
        let g3 = RpcGate()
        let s3 = try ConcurrentRpcServer(label: "oq-mut-disc-ok-3") { _, _, reqId in
            g3.signalArrived()
            g3.waitRelease()
            return Data("{\"id\":\"\(reqId)\",\"result\":\(staleSnapshotJSON)}".utf8)
        }
        defer { g3.signalRelease(); s3.stop() }
        let store3 = await makeTestStore(socketPath: s3.socketPath)
        let discardTask = Task { @MainActor in
            await store3.discardOfflineMutation(id: "mut-1")
        }
        await g3.waitArrived()
        store3.disconnect()
        g3.signalRelease()
        await discardTask.value
        #expect(store3.offlineQueue == .empty)
        #expect(store3.offlineQueueError == nil)

        // Error path + disconnect while in flight
        let encoder = JSONEncoder()
        let g4 = RpcGate()
        let errorServer = try ConcurrentRpcServer(label: "oq-mut-disc-err") { method, _, reqId in
            g4.signalArrived()
            g4.waitRelease()
            return (try? encoder.encode(RpcErrorEnvelope(id: reqId, error: TestRpcError(code: -32000, message: "failed \(method)")))) ?? Data()
        }
        defer { g4.signalRelease(); errorServer.stop() }

        let store4 = await makeTestStore(socketPath: errorServer.socketPath)
        let errDiscardTask = Task { @MainActor in
            await store4.discardOfflineMutation(id: "mut-err")
        }
        await g4.waitArrived()
        store4.disconnect()
        g4.signalRelease()
        await errDiscardTask.value
        #expect(store4.offlineQueue == .empty)
        #expect(store4.offlineQueueError == nil)
    }
}
