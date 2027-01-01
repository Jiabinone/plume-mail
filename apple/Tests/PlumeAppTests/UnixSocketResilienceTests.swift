import Darwin
import Foundation
import Testing
import PlumeModels
import PlumeAppCore
@testable import PlumeClient

private func makeTempSocketPath(_ label: String) -> String {
    "/tmp/plume-\(label)-\(UUID().uuidString.prefix(8)).sock"
}

private func bindListeningUnixSocket(at path: String) throws -> Int32 {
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
    guard Darwin.listen(fd, 8) == 0 else {
        let err = errno
        Darwin.close(fd)
        throw PlumeClientError.connectionFailed("listen() failed: errno \(err)")
    }
    return fd
}

private func acceptWithTimeout(listenFd: Int32, timeoutMs: Int32 = 5_000) -> Int32 {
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

private func writeAllTestBytes(fd: Int32, data: Data) -> Bool {
    data.withUnsafeBytes { rawBuf in
        guard let base = rawBuf.baseAddress else { return true }
        var sent = 0
        while sent < data.count {
            let n = Darwin.write(fd, base.advanced(by: sent), data.count - sent)
            if n < 0 {
                if errno == EINTR { continue }
                return false
            }
            if n == 0 { return false }
            sent += n
        }
        return true
    }
}

private func readLineTestBytes(fd: Int32) -> Data? {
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

private func spawnBackgroundThread(_ work: @escaping @Sendable () -> Void) -> Task<Void, Never> {
    let (stream, cont) = AsyncStream<Void>.makeStream()
    Thread.detachNewThread {
        defer { cont.finish() }
        work()
    }
    return Task {
        for await _ in stream {}
    }
}

@Test func unixRpcRoundtripSucceedsAgainstLocalSocketListener() async throws {
    let sockPath = makeTempSocketPath("rpc-ok")
    defer { unlink(sockPath) }

    let listenFd = try bindListeningUnixSocket(at: sockPath)
    defer { Darwin.close(listenFd) }

    let server = spawnBackgroundThread {
        let conn = acceptWithTimeout(listenFd: listenFd)
        guard conn >= 0 else { return }
        defer { Darwin.close(conn) }

        guard let line = readLineTestBytes(fd: conn),
              let req = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
              let id = req["id"] as? String else {
            return
        }
        let resp: [String: Any] = [
            "id": id,
            "result": [
                "version": "0.1.0",
                "pid": 42,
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
                    "subscriptions": 0,
                    "inbox_promotions": 0,
                    "inbox_newsletters": 0,
                ],
            ],
        ]
        if var payload = try? JSONSerialization.data(withJSONObject: resp) {
            payload.append(0x0A)
            _ = writeAllTestBytes(fd: conn, data: payload)
        }
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath), localSocketTimeoutSeconds: 2.0)
    let status = try await client.status()
    await server.value

    #expect(status.pid == 42)
    #expect(status.totalUnread == 2)
}

@Test func unixRpcTimesOutCleanlyAgainstSilentServer() async throws {
    let sockPath = makeTempSocketPath("rpc-timeout")
    defer { unlink(sockPath) }

    let listenFd = try bindListeningUnixSocket(at: sockPath)
    defer { Darwin.close(listenFd) }

    let (releaseStream, releaseCont) = AsyncStream<Void>.makeStream()
    let server = spawnBackgroundThread {
        let conn = acceptWithTimeout(listenFd: listenFd)
        guard conn >= 0 else { return }
        defer { Darwin.close(conn) }
        // Read the request so client write finishes, then hold the socket open silently.
        _ = readLineTestBytes(fd: conn)
        let sem = DispatchSemaphore(value: 0)
        Task {
            for await _ in releaseStream {}
            sem.signal()
        }
        _ = sem.wait(timeout: .now() + 5.0)
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath), localSocketTimeoutSeconds: 0.08)
    let startedAt = Date()
    do {
        _ = try await client.status()
        Issue.record("Expected status() to time out against silent server")
    } catch let error as PlumeClientError {
        if case .connectionFailed(let msg) = error {
            #expect(msg.localizedCaseInsensitiveContains("timed out") || msg.contains("35") || msg.contains("60"))
        } else {
            Issue.record("Expected connectionFailed timeout error, got \(error)")
        }
    }
    let elapsed = Date().timeIntervalSince(startedAt)
    releaseCont.finish()
    await server.value

    #expect(elapsed >= 0.04)
    #expect(elapsed < 1.0)
}

@Test func unixRpcRejectsOversizedFrameOver16MiB() async throws {
    #expect(UnixRpcRunner.defaultMaxFrameBytes == 16 * 1024 * 1024)
    let testLimit = 64 * 1024
    let sockPath = makeTempSocketPath("rpc-oversized")
    defer { unlink(sockPath) }

    let listenFd = try bindListeningUnixSocket(at: sockPath)
    defer { Darwin.close(listenFd) }

    let server = spawnBackgroundThread {
        let conn = acceptWithTimeout(listenFd: listenFd)
        guard conn >= 0 else { return }
        defer { Darwin.close(conn) }

        _ = readLineTestBytes(fd: conn)
        // Send testLimit + 4 KiB without a newline (exceeding frame cap).
        let oversizedChunk = Data(repeating: 0x41, count: 4 * 1024)
        let chunksToSend = testLimit / oversizedChunk.count + 2
        for _ in 0..<chunksToSend {
            if !writeAllTestBytes(fd: conn, data: oversizedChunk) {
                break
            }
        }
    }

    let client = PlumeAPIClient(
        config: .localSocket(path: sockPath),
        localSocketTimeoutSeconds: 5.0,
        localSocketMaxFrameBytes: testLimit
    )
    do {
        _ = try await client.status()
        Issue.record("Expected oversized frame to be rejected with invalidResponse")
    } catch let error as PlumeClientError {
        if case .invalidResponse(let msg) = error {
            #expect(msg.contains("\(testLimit)") || msg.localizedCaseInsensitiveContains("exceeds"))
        } else {
            Issue.record("Expected invalidResponse for oversized frame, got \(error)")
        }
    }
    await server.value
}

@Test func unixEventRunnerStopsCleanlyOnOversizedEventFrameOver16MiB() async throws {
    #expect(UnixEventRunner.defaultMaxFrameBytes == 16 * 1024 * 1024)
    let testLimit = 64 * 1024
    let sockPath = makeTempSocketPath("ev-oversized")
    defer { unlink(sockPath) }

    let listenFd = try bindListeningUnixSocket(at: sockPath)
    defer { Darwin.close(listenFd) }

    let server = spawnBackgroundThread {
        let conn = acceptWithTimeout(listenFd: listenFd)
        guard conn >= 0 else { return }
        defer { Darwin.close(conn) }

        _ = readLineTestBytes(fd: conn)
        let ack = Data("{\"id\":\"sub\",\"result\":{\"subscribed\":true}}\n".utf8)
        _ = writeAllTestBytes(fd: conn, data: ack)

        let oversizedChunk = Data(repeating: 0x42, count: 4 * 1024)
        let chunksToSend = testLimit / oversizedChunk.count + 2
        for _ in 0..<chunksToSend {
            if !writeAllTestBytes(fd: conn, data: oversizedChunk) {
                break
            }
        }
    }

    let (stream, continuation) = AsyncStream<DaemonEvent>.makeStream()
    let runner = UnixEventRunner(path: sockPath, maxFrameBytes: testLimit, continuation: continuation)
    let startedAt = Date()
    await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
        runner.start(done: done)
    }
    let elapsed = Date().timeIntervalSince(startedAt)
    continuation.finish()
    var yieldedCount = 0
    for await _ in stream {
        yieldedCount += 1
    }
    await server.value

    #expect(yieldedCount == 0)
    #expect(elapsed < 3.0)
}

@Test func unixRpcHandlesBrokenPipeWithoutSigpipeCrash() async throws {
    let sockPath = makeTempSocketPath("rpc-epipe")
    defer { unlink(sockPath) }

    let listenFd = try bindListeningUnixSocket(at: sockPath)
    defer { Darwin.close(listenFd) }

    let server = spawnBackgroundThread {
        let conn = acceptWithTimeout(listenFd: listenFd)
        guard conn >= 0 else { return }
        // Close immediately without reading so a multi-chunk client write hits EPIPE / ECONNRESET.
        Darwin.close(conn)
    }

    let largePayload = Data(repeating: 0x7A, count: 512 * 1024)
    do {
        let runner = UnixRpcRunner(
            path: sockPath,
            payload: largePayload,
            timeoutSeconds: 2.0
        )
        _ = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
            runner.start(continuation: continuation)
        }
        Issue.record("Expected broken pipe error when peer closed socket")
    } catch let error as PlumeClientError {
        switch error {
        case .connectionFailed:
            break
        case .invalidResponse:
            // Also acceptable if write buffered completely before peer close triggered EOF on read.
            break
        default:
            Issue.record("Unexpected PlumeClientError: \(error)")
        }
    }
    await server.value
}

@Test func unixSocketIoRetriesOnEintrDuringReadAndWrite() throws {
    let expectedWriteData = Data("hello-eintr-world".utf8)
    var written = Data()
    var writeAttempts = 0

    try UnixSocketIO.writeAll(
        fd: 0,
        data: expectedWriteData,
        writeOp: { _, buf, count in
            writeAttempts += 1
            if writeAttempts == 1 || writeAttempts == 3 {
                errno = EINTR
                return -1
            }
            let chunkSize = min(5, count)
            if let buf {
                written.append(buf.assumingMemoryBound(to: UInt8.self), count: chunkSize)
            }
            return chunkSize
        }
    )
    #expect(written == expectedWriteData)
    #expect(writeAttempts > 4)

    enum MockReadStep {
        case failure(Int32)
        case success([UInt8])
    }
    let responseChunks: [MockReadStep] = [
        .failure(EINTR),
        .success(Array("{\"ok\":".utf8)),
        .failure(EINTR),
        .success(Array("true}\n".utf8)),
    ]
    var readIndex = 0
    let frame = try UnixSocketIO.readLineFrame(
        fd: 0,
        maxFrameBytes: 1024,
        readOp: { _, buf, maxCount in
            let step = responseChunks[readIndex]
            readIndex += 1
            switch step {
            case .failure(let err):
                errno = err
                return -1
            case .success(let bytes):
                let count = min(bytes.count, maxCount)
                if let buf {
                    let typed = buf.assumingMemoryBound(to: UInt8.self)
                    for i in 0..<count {
                        typed[i] = bytes[i]
                    }
                }
                return count
            }
        }
    )
    #expect(String(data: frame, encoding: .utf8) == #"{"ok":true}"#)
    #expect(readIndex == responseChunks.count)
}

private func waitForClientEof(conn: Int32, timeoutMs: Int32 = 5_000) -> Bool {
    var pfd = pollfd(fd: conn, events: Int16(POLLIN), revents: 0)
    let pollRes = Darwin.poll(&pfd, 1, timeoutMs)
    guard pollRes > 0 else { return false }
    var buf = [UInt8](repeating: 0, count: 64)
    let n = Darwin.read(conn, &buf, buf.count)
    return n == 0
}

@Test func unixEventRunnerCancelUnblocksBlockedReadWithinOneSecond() async throws {
    let sockPath = makeTempSocketPath("ev-cancel")
    defer { unlink(sockPath) }

    let listenFd = try bindListeningUnixSocket(at: sockPath)
    defer { Darwin.close(listenFd) }

    let (eofStream, eofCont) = AsyncStream<Bool>.makeStream()
    let releaseSem = DispatchSemaphore(value: 0)
    let server = spawnBackgroundThread {
        let conn = acceptWithTimeout(listenFd: listenFd)
        guard conn >= 0 else {
            eofCont.yield(false)
            eofCont.finish()
            return
        }
        defer { Darwin.close(conn) }

        _ = readLineTestBytes(fd: conn)
        let ackAndEvent = Data(
            "{\"id\":\"sub\",\"result\":{\"subscribed\":true}}\n{\"type\":\"heartbeat\",\"ts\":1735276800}\n".utf8
        )
        _ = writeAllTestBytes(fd: conn, data: ackAndEvent)

        eofCont.yield(waitForClientEof(conn: conn))
        eofCont.finish()
        _ = releaseSem.wait(timeout: .now() + 5.0)
    }

    let (stream, continuation) = AsyncStream<DaemonEvent>.makeStream()
    let runner = UnixEventRunner(path: sockPath, continuation: continuation)
    let runnerTask = Task {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            runner.start(done: done)
        }
    }

    var receivedHeartbeat = false
    for await event in stream {
        if case .heartbeat = event {
            receivedHeartbeat = true
            break
        }
    }
    #expect(receivedHeartbeat)

    let cancelStartedAt = Date()
    runner.cancel()
    await runnerTask.value
    let cancelElapsed = Date().timeIntervalSince(cancelStartedAt)
    continuation.finish()

    var sawEof = false
    for await gotEof in eofStream {
        sawEof = gotEof
        break
    }
    releaseSem.signal()
    await server.value

    #expect(sawEof)
    #expect(cancelElapsed < 1.0)
}

@Test func subscribeEventsCancellationUnblocksAndClosesSocketWithinOneSecond() async throws {
    let sockPath = makeTempSocketPath("sub-cancel")
    defer { unlink(sockPath) }

    let listenFd = try bindListeningUnixSocket(at: sockPath)
    defer { Darwin.close(listenFd) }

    let (eofStream, eofCont) = AsyncStream<Bool>.makeStream()
    let server = spawnBackgroundThread {
        let conn = acceptWithTimeout(listenFd: listenFd)
        guard conn >= 0 else {
            eofCont.yield(false)
            eofCont.finish()
            return
        }
        defer { Darwin.close(conn) }

        _ = readLineTestBytes(fd: conn)
        let ackAndEvent = Data(
            "{\"id\":\"sub\",\"result\":{\"subscribed\":true}}\n{\"type\":\"heartbeat\",\"ts\":1735276801}\n".utf8
        )
        _ = writeAllTestBytes(fd: conn, data: ackAndEvent)

        eofCont.yield(waitForClientEof(conn: conn))
        eofCont.finish()
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath))
    let stream = await client.subscribeEvents()

    let (firstEventStream, firstEventCont) = AsyncStream<Void>.makeStream()
    let consumerTask = Task {
        for await event in stream {
            if case .heartbeat = event {
                firstEventCont.yield(())
                firstEventCont.finish()
            }
        }
    }

    for await _ in firstEventStream { break }

    let cancelStartedAt = Date()
    consumerTask.cancel()
    await consumerTask.value

    var sawEof = false
    for await gotEof in eofStream {
        sawEof = gotEof
        break
    }
    let cancelElapsed = Date().timeIntervalSince(cancelStartedAt)
    await server.value

    #expect(sawEof)
    #expect(cancelElapsed < 1.0)
}

@Test func unixEventRunnerPreCancelledBeforeStartExitsImmediatelyWithoutConnecting() async throws {
    let sockPath = makeTempSocketPath("ev-precancel")
    defer { unlink(sockPath) }

    let listenFd = try bindListeningUnixSocket(at: sockPath)
    defer { Darwin.close(listenFd) }

    let (stream, continuation) = AsyncStream<DaemonEvent>.makeStream()
    let runner = UnixEventRunner(path: sockPath, continuation: continuation)
    runner.cancel()

    let startedAt = Date()
    await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
        runner.start(done: done)
    }
    let elapsed = Date().timeIntervalSince(startedAt)
    continuation.finish()
    for await _ in stream {}

    // Listener should not have received any pending connection.
    var pfd = pollfd(fd: listenFd, events: Int16(POLLIN), revents: 0)
    let pollRes = Darwin.poll(&pfd, 1, 50)
    #expect(pollRes == 0)
    #expect(elapsed < 0.5)
}

@Test func makeSocketTimevalGuardsNonFiniteAndOutOfRangeValues() {
    let defaultSec = Int(UnixRpcRunner.defaultTimeoutSeconds)

    let nanTv = makeSocketTimeval(seconds: .nan)
    #expect(nanTv.tv_sec == defaultSec)
    #expect(nanTv.tv_usec == 0)

    let posInfTv = makeSocketTimeval(seconds: .infinity)
    #expect(posInfTv.tv_sec == defaultSec)
    #expect(posInfTv.tv_usec == 0)

    let negInfTv = makeSocketTimeval(seconds: -.infinity)
    #expect(negInfTv.tv_sec == defaultSec)
    #expect(negInfTv.tv_usec == 0)

    let hugeTv = makeSocketTimeval(seconds: 1e20)
    #expect(hugeTv.tv_sec == 86_400)
    #expect(hugeTv.tv_usec == 0)

    let tinyTv = makeSocketTimeval(seconds: -5.0)
    #expect(tinyTv.tv_sec == 0)
    #expect(tinyTv.tv_usec == 1_000)
}

@Test func unixRpcTaskCancellationAgainstSilentServerUnblocksAndClosesSocketWithinOneSecond() async throws {
    let sockPath = makeTempSocketPath("rpc-cancel")
    defer { unlink(sockPath) }

    let listenFd = try bindListeningUnixSocket(at: sockPath)
    defer { Darwin.close(listenFd) }

    let (receivedReqStream, receivedReqCont) = AsyncStream<Void>.makeStream()
    let (eofStream, eofCont) = AsyncStream<Bool>.makeStream()

    let server = spawnBackgroundThread {
        let conn = acceptWithTimeout(listenFd: listenFd)
        guard conn >= 0 else {
            receivedReqCont.finish()
            eofCont.yield(false)
            eofCont.finish()
            return
        }
        defer { Darwin.close(conn) }

        // Read the incoming RPC line, then stay completely silent until client closes.
        _ = readLineTestBytes(fd: conn)
        receivedReqCont.yield(())
        receivedReqCont.finish()

        eofCont.yield(waitForClientEof(conn: conn))
        eofCont.finish()
    }

    let client = PlumeAPIClient(config: .localSocket(path: sockPath), localSocketTimeoutSeconds: 30.0)
    let rpcTask = Task {
        try await client.status()
    }

    // Wait until the silent server has accepted the connection and read the request.
    for await _ in receivedReqStream { break }

    let cancelStartedAt = Date()
    rpcTask.cancel()

    var caughtCancellation = false
    do {
        _ = try await rpcTask.value
        Issue.record("Expected CancellationError when cancelling in-flight Unix RPC")
    } catch is CancellationError {
        caughtCancellation = true
    } catch {
        Issue.record("Expected CancellationError, got \(error)")
    }
    let cancelElapsed = Date().timeIntervalSince(cancelStartedAt)

    var sawEof = false
    for await gotEof in eofStream {
        sawEof = gotEof
        break
    }
    await server.value

    #expect(caughtCancellation)
    #expect(sawEof)
    #expect(cancelElapsed < 1.0)
}
