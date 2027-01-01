import Darwin
import Foundation
import Testing
import PlumeModels
@testable import PlumeAppCore
import PlumeClient
@testable import PlumeApp

@Test func syncHealthReportDecodesAllStates() throws {
    let json = """
    {
      "generated_at_ts": 1767000000,
      "accounts": [
        {
          "account_id": "gmail",
          "display_name": "Personal Gmail",
          "email": "jiabin@gmail.com",
          "protocol": "imap_smtp",
          "state": "idle",
          "idle_active": true,
          "last_sync_ts": 1766999900,
          "consecutive_errors": 0,
          "backoff_secs": null,
          "next_retry_ts": null,
          "last_error": null
        },
        {
          "account_id": "icloud",
          "display_name": "iCloud",
          "email": "jiabin@icloud.com",
          "protocol": "imap_smtp",
          "state": "backoff",
          "idle_active": false,
          "last_sync_ts": 1766998000,
          "consecutive_errors": 2,
          "backoff_secs": 30,
          "next_retry_ts": 1767000030,
          "last_error": "IMAP connection reset by peer"
        }
      ]
    }
    """.data(using: .utf8)!

    let report = try JSONDecoder().decode(SyncHealthReport.self, from: json)
    #expect(report.generatedAtTs == 1_767_000_000)
    #expect(report.accounts.count == 2)
    #expect(report.accounts[0].state == .idle)
    #expect(report.accounts[0].idleActive == true)
    #expect(report.accounts[1].state == .backoff)
    #expect(report.accounts[1].consecutiveErrors == 2)
    #expect(report.accounts[1].backoffSecs == 30)
    #expect(report.accounts[1].lastError == "IMAP connection reset by peer")
}

@Test func storageBreakdownDecodesAndComputesNormalizedSegments() throws {
    let json = """
    {
      "db_bytes": 1000000,
      "wal_bytes": 50000,
      "total_disk_bytes": 3050000,
      "message_count": 120,
      "cached_body_count": 120,
      "cached_body_bytes": 600000,
      "cached_attachment_count": 4,
      "cached_attachment_bytes": 2000000,
      "ai_cache_count": 8,
      "ai_cache_bytes": 100000,
      "metadata_and_index_bytes": 350000,
      "accounts": [
        {
          "account_id": "work",
          "display_name": "Work AliMail",
          "email": "jiabin@studio.example.com",
          "message_count": 80,
          "body_bytes": 400000,
          "attachment_count": 3,
          "attachment_bytes": 1500000
        }
      ]
    }
    """.data(using: .utf8)!

    let breakdown = try JSONDecoder().decode(StorageBreakdown.self, from: json)
    #expect(breakdown.totalDiskBytes == 3_050_000)
    #expect(breakdown.accounts.count == 1)
    #expect(breakdown.accounts[0].totalBytes == 1_900_000)

    let segments = breakdown.segments
    #expect(segments.count == 4)
    let fractionSum = segments.reduce(0.0) { $0 + $1.fraction }
    #expect(abs(fractionSum - 1.0) < 0.0001)
    #expect(segments.first(where: { $0.kind == .attachments })?.bytes == 2_000_000)
    #expect(!PlumeByteFormatter.format(breakdown.totalDiskBytes).isEmpty)
}

@Test func cachePruneAndVacuumResultsDecodeCleanly() throws {
    let pruneJson = """
    {
      "pruned_attachments": 3,
      "reclaimed_attachment_bytes": 860160,
      "cleared_ai_entries": 4,
      "reclaimed_ai_bytes": 16384,
      "total_reclaimed_bytes": 876544
    }
    """.data(using: .utf8)!

    let prune = try JSONDecoder().decode(CachePruneResult.self, from: pruneJson)
    #expect(prune.prunedAttachments == 3)
    #expect(prune.clearedAiEntries == 4)
    #expect(prune.totalReclaimedBytes == 876_544)

    let vacuumJson = """
    {
      "before_bytes": 2097152,
      "after_bytes": 1572864,
      "reclaimed_bytes": 524288
    }
    """.data(using: .utf8)!

    let vacuum = try JSONDecoder().decode(VacuumResult.self, from: vacuumJson)
    #expect(vacuum.beforeBytes == 2_097_152)
    #expect(vacuum.afterBytes == 1_572_864)
    #expect(vacuum.reclaimedBytes == 524_288)
}

@Test func diagnosticsLocalizationKeysHaveCompleteEnAndZhParity() {
    let requiredKeys = [
        "diagnostics.sync_health.title",
        "diagnostics.sync_health.refresh",
        "diagnostics.sync_health.empty",
        "diagnostics.loading",
        "diagnostics.error.load_failed",
        "diagnostics.sync_health.state.healthy",
        "diagnostics.sync_health.state.idle",
        "diagnostics.sync_health.state.syncing",
        "diagnostics.sync_health.state.backoff",
        "diagnostics.sync_health.state.error",
        "diagnostics.sync_health.state.disabled",
        "diagnostics.sync_health.retry",
        "diagnostics.sync_health.sync_now",
        "diagnostics.sync_health.last_sync",
        "diagnostics.sync_health.never_synced",
        "diagnostics.sync_health.error_meta",
        "diagnostics.sync_health.error_count",
        "diagnostics.storage.title",
        "diagnostics.storage.total_on_disk",
        "diagnostics.storage.segment.bodies",
        "diagnostics.storage.segment.attachments",
        "diagnostics.storage.segment.ai_cache",
        "diagnostics.storage.segment.metadata",
        "diagnostics.storage.per_account",
        "diagnostics.storage.message_count.one",
        "diagnostics.storage.message_count.other",
        "diagnostics.storage.attachment_count.one",
        "diagnostics.storage.attachment_count.other",
        "diagnostics.storage.action.prune_30d",
        "diagnostics.storage.action.clear_ai",
        "diagnostics.storage.action.vacuum",
        "diagnostics.storage.feedback.pruned",
        "diagnostics.storage.feedback.nothing_to_prune",
        "diagnostics.storage.feedback.ai_cleared",
        "diagnostics.storage.feedback.ai_empty",
        "diagnostics.storage.feedback.vacuumed",
        "diagnostics.storage.feedback.vacuum_compact",
        "diagnostics.storage.note",
    ]

    for key in requiredKeys {
        let en = L10n.string(key, localeCode: "en")
        let zh = L10n.string(key, localeCode: "zh-Hans")
        #expect(en != key, "Missing English localization for \(key)")
        #expect(zh != key, "Missing Simplified Chinese localization for \(key)")
        #expect(!en.isEmpty)
        #expect(!zh.isEmpty)
    }
}

@Test func byteFormatterRespectsExplicitAppLocale() {
    let enSmall = PlumeByteFormatter.format(584, localeCode: "en")
    #expect(enSmall == "584 bytes")
    #expect(!enSmall.contains("字节"))

    let zhSmall = PlumeByteFormatter.format(584, localeCode: "zh-Hans")
    #expect(zhSmall.contains("584"))
    #expect(zhSmall.contains("字节"))

    let enOne = PlumeByteFormatter.format(1, localeCode: "en")
    #expect(enOne == "1 byte")
}

@Test func storageAccountMetaPluralizesCorrectlyInEnglishAndChinese() {
    #expect(
        PlumeStorageFormatter.accountMeta(messageCount: 1, attachmentCount: 1, localeCode: "en")
            == "1 message · 1 cached attachment"
    )
    #expect(
        PlumeStorageFormatter.accountMeta(messageCount: 1, attachmentCount: 2, localeCode: "en")
            == "1 message · 2 cached attachments"
    )
    #expect(
        PlumeStorageFormatter.accountMeta(messageCount: 3, attachmentCount: 1, localeCode: "en")
            == "3 messages · 1 cached attachment"
    )
    #expect(
        PlumeStorageFormatter.accountMeta(messageCount: 0, attachmentCount: 0, localeCode: "en")
            == "0 messages · 0 cached attachments"
    )
    #expect(
        PlumeStorageFormatter.accountMeta(messageCount: 1, attachmentCount: 1, localeCode: "zh-Hans")
            == "1 封邮件 · 1 个缓存附件"
    )
}

@Test func storageBreakdownBarWidthsNeverExceedUsableWidthForSkewedDistributions() {
    let skewed = StorageBreakdown(
        dbBytes: 100_000_003,
        walBytes: 0,
        totalDiskBytes: 100_000_003,
        messageCount: 10,
        cachedBodyCount: 10,
        cachedBodyBytes: 100_000_000,
        cachedAttachmentCount: 1,
        cachedAttachmentBytes: 1,
        aiCacheCount: 1,
        aiCacheBytes: 1,
        metadataAndIndexBytes: 1,
        accounts: []
    )

    // Standard width: 3 tiny segments hit 4pt floor, dominant segment shrinks so total == usableWidth
    let gap = 2.0
    let totalWidth = 200.0
    let widths = skewed.barWidths(totalWidth: totalWidth, minWidth: 4, gap: gap)
    #expect(widths.count == 4)
    let usableWidth = totalWidth - Double(widths.count - 1) * gap
    let sum = widths.reduce(0.0) { $0 + $1.width }
    #expect(sum <= usableWidth + 0.0001)
    #expect(abs(sum - usableWidth) < 0.0001)
    for seg in widths where seg.kind != .bodies {
        #expect(abs(seg.width - 4.0) < 0.0001)
    }
    let bodiesWidth = widths.first(where: { $0.kind == .bodies })!.width
    #expect(abs(bodiesWidth - (usableWidth - 12.0)) < 0.0001)

    // Very narrow container where 4 * minWidth > usableWidth still never clips
    let narrowTotal = 16.0
    let narrowWidths = skewed.barWidths(totalWidth: narrowTotal, minWidth: 4, gap: gap)
    let narrowUsable = narrowTotal - Double(narrowWidths.count - 1) * gap
    let narrowSum = narrowWidths.reduce(0.0) { $0 + $1.width }
    #expect(narrowSum <= narrowUsable + 0.0001)
}

@Test func storageBreakdownEffectiveTotalBytesFallsBackToSegmentSumWhenDiskTotalIsZero() {
    let inMemoryDemo = StorageBreakdown(
        dbBytes: 0,
        walBytes: 0,
        totalDiskBytes: 0,
        messageCount: 12,
        cachedBodyCount: 12,
        cachedBodyBytes: 42_000,
        cachedAttachmentCount: 0,
        cachedAttachmentBytes: 0,
        aiCacheCount: 4,
        aiCacheBytes: 3_600,
        metadataAndIndexBytes: 0,
        accounts: []
    )
    #expect(inMemoryDemo.segmentTotalBytes == 45_600)
    #expect(inMemoryDemo.effectiveTotalBytes == 45_600)

    let onDisk = StorageBreakdown(
        dbBytes: 120_000,
        walBytes: 8_000,
        totalDiskBytes: 130_000,
        messageCount: 12,
        cachedBodyCount: 12,
        cachedBodyBytes: 42_000,
        cachedAttachmentCount: 1,
        cachedAttachmentBytes: 2_000,
        aiCacheCount: 4,
        aiCacheBytes: 3_600,
        metadataAndIndexBytes: 82_400,
        accounts: []
    )
    #expect(onDisk.segmentTotalBytes == 130_000)
    #expect(onDisk.effectiveTotalBytes == 130_000)

    let empty = StorageBreakdown(
        dbBytes: 0,
        walBytes: 0,
        totalDiskBytes: 0,
        messageCount: 0,
        cachedBodyCount: 0,
        cachedBodyBytes: 0,
        cachedAttachmentCount: 0,
        cachedAttachmentBytes: 0,
        aiCacheCount: 0,
        aiCacheBytes: 0,
        metadataAndIndexBytes: 0,
        accounts: []
    )
    #expect(empty.segmentTotalBytes == 0)
    #expect(empty.effectiveTotalBytes == 0)
    #expect(empty.barWidths(totalWidth: 200).isEmpty)
}

@Test func diagnosticsStateResolverDistinguishesLoadingErrorAndEmptyWithoutSpinning() {
    // Loading with no data -> .loading
    #expect(
        DiagnosticsStateResolver.resolveSyncHealth(report: nil, isLoading: true, error: nil)
            == .loading
    )
    #expect(
        DiagnosticsStateResolver.resolveStorage(breakdown: nil, isLoading: true, error: nil)
            == .loading
    )

    // Load finished with RPC error and nil data -> .error (must NOT spin or misreport empty)
    #expect(
        DiagnosticsStateResolver.resolveSyncHealth(report: nil, isLoading: false, error: "RPC timeout")
            == .error("RPC timeout")
    )
    #expect(
        DiagnosticsStateResolver.resolveStorage(breakdown: nil, isLoading: false, error: "RPC timeout")
            == .error("RPC timeout")
    )

    // Load finished with nil data and no explicit error -> .error(nil) (never infinite spinner)
    #expect(
        DiagnosticsStateResolver.resolveSyncHealth(report: nil, isLoading: false, error: nil)
            == .error(nil)
    )
    #expect(
        DiagnosticsStateResolver.resolveStorage(breakdown: nil, isLoading: false, error: nil)
            == .error(nil)
    )

    // Valid empty report -> .empty
    let emptyReport = SyncHealthReport(generatedAtTs: 1_767_000_000, accounts: [])
    #expect(
        DiagnosticsStateResolver.resolveSyncHealth(report: emptyReport, isLoading: false, error: nil)
            == .empty
    )

    // Valid populated report & storage -> .loaded
    let account = AccountSyncHealth(
        accountId: "gmail",
        displayName: "Gmail",
        email: "user@gmail.com",
        protocolName: "imap_smtp",
        state: .idle,
        idleActive: true,
        lastSyncTs: 1_767_000_000,
        consecutiveErrors: 0,
        backoffSecs: nil,
        nextRetryTs: nil,
        lastError: nil
    )
    let populatedReport = SyncHealthReport(generatedAtTs: 1_767_000_000, accounts: [account])
    #expect(
        DiagnosticsStateResolver.resolveSyncHealth(report: populatedReport, isLoading: false, error: nil)
            == .loaded
    )

    let breakdown = StorageBreakdown(
        dbBytes: 1024,
        walBytes: 0,
        totalDiskBytes: 1024,
        messageCount: 1,
        cachedBodyCount: 1,
        cachedBodyBytes: 512,
        cachedAttachmentCount: 0,
        cachedAttachmentBytes: 0,
        aiCacheCount: 0,
        aiCacheBytes: 0,
        metadataAndIndexBytes: 512,
        accounts: []
    )
    #expect(
        DiagnosticsStateResolver.resolveStorage(breakdown: breakdown, isLoading: false, error: nil)
            == .loaded
    )
}

private final class DiagnosticsTestRpcServer: @unchecked Sendable {
    let socketPath: String
    private let listenFd: Int32
    private let stopLock = NSLock()
    private var stopped = false
    private let handler: @Sendable (String, String) -> Data

    init(label: String, handler: @escaping @Sendable (String, String) -> Data) throws {
        self.socketPath = "/tmp/plume-diag-\(label)-\(UUID().uuidString.prefix(8)).sock"
        self.handler = handler
        unlink(socketPath)
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else {
            throw PlumeClientError.connectionFailed("socket() failed: errno \(errno)")
        }
        var noSigPipe: Int32 = 1
        _ = Darwin.setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(socketPath.utf8)
        withUnsafeMutableBytes(of: &addr.sun_path) { buf in
            for (i, b) in bytes.enumerated() { buf[i] = b }
            buf[bytes.count] = 0
        }
        let bindRes = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.bind(fd, sa, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bindRes == 0, Darwin.listen(fd, 64) == 0 else {
            Darwin.close(fd)
            throw PlumeClientError.connectionFailed("bind/listen failed: errno \(errno)")
        }
        self.listenFd = fd
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.acceptLoop()
        }
    }

    private func isStopped() -> Bool {
        stopLock.lock()
        defer { stopLock.unlock() }
        return stopped
    }

    private func acceptLoop() {
        while !isStopped() {
            var pfd = pollfd(fd: listenFd, events: Int16(POLLIN), revents: 0)
            let res = Darwin.poll(&pfd, 1, 50)
            if res <= 0 { continue }
            let clientFd = Darwin.accept(listenFd, nil, nil)
            if clientFd < 0 { continue }
            var noSigPipe: Int32 = 1
            _ = Darwin.setsockopt(clientFd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.handleClient(clientFd)
            }
        }
    }

    private func handleClient(_ fd: Int32) {
        defer { Darwin.close(fd) }
        var raw = Data()
        var buf = [UInt8](repeating: 0, count: 4096)
        while true {
            let n = Darwin.read(fd, &buf, buf.count)
            if n < 0 {
                if errno == EINTR { continue }
                return
            }
            if n == 0 { break }
            raw.append(contentsOf: buf[0..<n])
            if let nl = raw.firstIndex(of: 0x0A) {
                raw = Data(raw.prefix(upTo: nl))
                break
            }
        }
        guard !raw.isEmpty,
              let json = try? JSONSerialization.jsonObject(with: raw) as? [String: Any],
              let id = json["id"] as? String,
              let method = json["method"] as? String
        else { return }
        if method == "events.subscribe" {
            let ack = Data("{\"id\":\"\(id)\",\"result\":{\"subscribed\":true}}\n".utf8)
            _ = ack.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, ack.count) }
            while !isStopped() {
                Thread.sleep(forTimeInterval: 0.02)
            }
            return
        }
        var resp = handler(method, id)
        resp.append(0x0A)
        _ = resp.withUnsafeBytes { Darwin.write(fd, $0.baseAddress, resp.count) }
    }

    func stop() {
        stopLock.lock()
        stopped = true
        stopLock.unlock()
        Darwin.shutdown(listenFd, SHUT_RDWR)
        Darwin.close(listenFd)
        unlink(socketPath)
    }
}

private func makeDiagnosticsMockPayload(method: String, reqId: String) -> Data {
    switch method {
    case "status":
        return Data(#"{"id":"\#(reqId)","result":{"version":"0.1.1-test","pid":1,"uptime_secs":12,"demo_mode":false,"socket_path":null,"http_listen":null,"account_count":1,"total_unread":0,"smart_counts":{"unified_inbox":0,"needs_reply":0,"follow_up":0,"snoozed":0,"verification_codes":0,"starred":0,"scheduled":0,"drafts":0,"temp_mail":0,"subscriptions":0,"attachments":0,"inbox_primary":0,"inbox_vip":0,"inbox_updates":0,"inbox_promotions":0}}}"#.utf8)
    case "get_settings":
        let data = (try? JSONEncoder().encode(AppSettings())) ?? Data("{}".utf8)
        let body = String(data: data, encoding: .utf8) ?? "{}"
        return Data("{\"id\":\"\(reqId)\",\"result\":\(body)}".utf8)
    case "offline_queue.list":
        return Data("{\"id\":\"\(reqId)\",\"result\":{\"pending_count\":0,\"failed_count\":0,\"items\":[]}}".utf8)
    case "sync.health":
        return Data(#"{"id":"\#(reqId)","result":{"generated_at_ts":1767000000,"accounts":[{"account_id":"gmail","display_name":"Personal Gmail","email":"user@gmail.com","protocol":"imap_smtp","state":"idle","idle_active":true,"last_sync_ts":1766999900,"consecutive_errors":0,"backoff_secs":null,"next_retry_ts":null,"last_error":null}]}}"#.utf8)
    case "storage.stats":
        return Data(#"{"id":"\#(reqId)","result":{"db_bytes":2048,"wal_bytes":512,"total_disk_bytes":4096,"message_count":12,"cached_body_count":12,"cached_body_bytes":1024,"cached_attachment_count":1,"cached_attachment_bytes":512,"ai_cache_count":1,"ai_cache_bytes":256,"metadata_and_index_bytes":2304,"accounts":[]}}"#.utf8)
    default:
        return Data("{\"id\":\"\(reqId)\",\"result\":[]}".utf8)
    }
}

@MainActor
private func makeDiagnosticsTestStore(socketPath: String) async -> AppStore {
    setenv("PLUME_NO_HOTKEY", "1", 1)
    let store = AppStore()
    await store.client.updateConfig(.localSocket(path: socketPath))
    store.isConnected = true
    store.markAsReadDelay = .manual
    return store
}

@Test @MainActor func applyConnectionSettingsReloadsSyncHealthAndStorageDiagnostics() async throws {
    let defaults = UserDefaults.standard
    let savedMode = defaults.object(forKey: "plume.connectionMode")
    let savedSocket = defaults.object(forKey: "plume.localSocketPath")
    let savedURL = defaults.object(forKey: "plume.remoteBaseURL")
    let savedToken = defaults.object(forKey: "plume.remoteToken")
    defer {
        for (key, val) in [
            ("plume.connectionMode", savedMode),
            ("plume.localSocketPath", savedSocket),
            ("plume.remoteBaseURL", savedURL),
            ("plume.remoteToken", savedToken),
        ] {
            if let val { defaults.set(val, forKey: key) } else { defaults.removeObject(forKey: key) }
        }
    }

    let server = try DiagnosticsTestRpcServer(label: "apply-reconnect") { method, reqId in
        makeDiagnosticsMockPayload(method: method, reqId: reqId)
    }
    defer { server.stop() }

    let store = await makeDiagnosticsTestStore(socketPath: server.socketPath)
    defer { store.disconnect() }
    store.connectionMode = "local"
    store.localSocketPath = server.socketPath

    await store.applyConnectionSettings()

    #expect(store.isConnected == true)
    #expect(store.isLoadingDiagnostics == false)
    #expect(store.diagnosticsError == nil)
    #expect(store.syncHealthReport?.accounts.count == 1)
    #expect(store.storageBreakdown?.totalDiskBytes == 4096)
}

private final class DiagnosticsTestGate: @unchecked Sendable {
    private let cond = NSCondition()
    private var entered = false
    private var released = false

    func enterAndWait(timeout: TimeInterval = 2.0) {
        cond.lock()
        entered = true
        cond.broadcast()
        let deadline = Date().addingTimeInterval(timeout)
        while !released && Date() < deadline {
            cond.wait(until: deadline)
        }
        cond.unlock()
    }

    func waitUntilEntered(timeout: TimeInterval = 2.0) async {
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                self.cond.lock()
                let deadline = Date().addingTimeInterval(timeout)
                while !self.entered && Date() < deadline {
                    self.cond.wait(until: deadline)
                }
                self.cond.unlock()
                cont.resume()
            }
        }
    }

    func release() {
        cond.lock()
        released = true
        cond.broadcast()
        cond.unlock()
    }
}

@Test @MainActor func refreshDiagnosticsForceSupersedesStaleInFlightCallAfterDisconnect() async throws {
    let gate = DiagnosticsTestGate()

    let slowServer = try DiagnosticsTestRpcServer(label: "stale-diag") { method, reqId in
        if method == "sync.health" {
            gate.enterAndWait()
        }
        return makeDiagnosticsMockPayload(method: method, reqId: reqId)
    }
    defer {
        gate.release()
        slowServer.stop()
    }

    let fastServer = try DiagnosticsTestRpcServer(label: "fresh-diag") { method, reqId in
        if method == "storage.stats" {
            return Data(#"{"id":"\#(reqId)","result":{"db_bytes":4096,"wal_bytes":0,"total_disk_bytes":8192,"message_count":20,"cached_body_count":20,"cached_body_bytes":2048,"cached_attachment_count":2,"cached_attachment_bytes":1024,"ai_cache_count":1,"ai_cache_bytes":512,"metadata_and_index_bytes":4608,"accounts":[]}}"#.utf8)
        }
        return makeDiagnosticsMockPayload(method: method, reqId: reqId)
    }
    defer { fastServer.stop() }

    let store = await makeDiagnosticsTestStore(socketPath: slowServer.socketPath)
    defer { store.disconnect() }

    let staleTask = Task { @MainActor in
        await store.refreshDiagnostics()
    }
    await gate.waitUntilEntered()

    // Disconnect invalidates the stale in-flight call and switches to the fresh server.
    store.disconnect()
    #expect(store.isLoadingDiagnostics == false)
    await store.client.updateConfig(.localSocket(path: fastServer.socketPath))

    await store.refreshDiagnostics(force: true)
    #expect(store.isLoadingDiagnostics == false)
    #expect(store.diagnosticsError == nil)
    #expect(store.storageBreakdown?.totalDiskBytes == 8192)

    // Releasing the stale call must NOT clobber the fresh diagnostics or loading flag.
    gate.release()
    await staleTask.value

    #expect(store.isLoadingDiagnostics == false)
    #expect(store.storageBreakdown?.totalDiskBytes == 8192)
}
