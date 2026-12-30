import Darwin
import Foundation
import PlumeModels

internal func makeSocketTimeval(seconds: TimeInterval) -> timeval {
    let clamped = seconds.isFinite
        ? min(max(0.001, seconds), 86_400.0)
        : UnixRpcRunner.defaultTimeoutSeconds
    var wholeSeconds = Int(clamped)
    var micros = Int32(((clamped - Double(wholeSeconds)) * 1_000_000.0).rounded())
    if micros >= 1_000_000 {
        wholeSeconds += 1
        micros -= 1_000_000
    }
    return timeval(tv_sec: wholeSeconds, tv_usec: micros)
}

private func setSocketOption<T>(fd: Int32, option: Int32, name: String, value: T) throws {
    var val = value
    let result = withUnsafePointer(to: &val) { ptr in
        Darwin.setsockopt(fd, SOL_SOCKET, option, ptr, socklen_t(MemoryLayout<T>.size))
    }
    guard result == 0 else {
        let err = errno
        Darwin.close(fd)
        throw PlumeClientError.connectionFailed("setsockopt(\(name)) failed: errno \(err)")
    }
}

private func connectUnixSocket(
    path: String,
    receiveTimeoutSeconds: TimeInterval? = nil,
    sendTimeoutSeconds: TimeInterval? = nil
) throws -> Int32 {
    let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else {
        throw PlumeClientError.connectionFailed("socket() failed: errno \(errno)")
    }
    try setSocketOption(fd: fd, option: SO_NOSIGPIPE, name: "SO_NOSIGPIPE", value: Int32(1))
    if let receiveTimeoutSeconds {
        try setSocketOption(
            fd: fd,
            option: SO_RCVTIMEO,
            name: "SO_RCVTIMEO",
            value: makeSocketTimeval(seconds: receiveTimeoutSeconds)
        )
    }
    if let sendTimeoutSeconds {
        try setSocketOption(
            fd: fd,
            option: SO_SNDTIMEO,
            name: "SO_SNDTIMEO",
            value: makeSocketTimeval(seconds: sendTimeoutSeconds)
        )
    }
    var addr = sockaddr_un()
    addr.sun_family = sa_family_t(AF_UNIX)
    let pathBytes = Array(path.utf8)
    let maxLen = MemoryLayout.size(ofValue: addr.sun_path) - 1
    guard pathBytes.count <= maxLen else {
        Darwin.close(fd)
        throw PlumeClientError.connectionFailed("socket path too long: \(path)")
    }
    withUnsafeMutableBytes(of: &addr.sun_path) { buf in
        for (i, b) in pathBytes.enumerated() {
            buf[i] = b
        }
        buf[pathBytes.count] = 0
    }
    let addrLen = socklen_t(MemoryLayout<sockaddr_un>.size)
    while true {
        let res = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                Darwin.connect(fd, sa, addrLen)
            }
        }
        if res == 0 {
            break
        }
        let err = errno
        if err == EINTR {
            continue
        }
        if err == EISCONN {
            break
        }
        Darwin.close(fd)
        throw PlumeClientError.connectionFailed("connect(\(path)) failed: errno \(err)")
    }
    return fd
}

enum UnixSocketIO {
    static func writeAll(
        fd: Int32,
        data: Data,
        writeOp: (Int32, UnsafeRawPointer?, Int) -> Int = Darwin.write
    ) throws {
        try data.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.baseAddress else { return }
            var sent = 0
            while sent < data.count {
                let n = writeOp(fd, base.advanced(by: sent), data.count - sent)
                if n < 0 {
                    let err = errno
                    if err == EINTR {
                        continue
                    }
                    if err == EAGAIN || err == EWOULDBLOCK {
                        throw PlumeClientError.connectionFailed("write() timed out: errno \(err)")
                    }
                    throw PlumeClientError.connectionFailed("write() failed: errno \(err)")
                }
                if n == 0 {
                    throw PlumeClientError.connectionFailed("write() returned 0 bytes")
                }
                sent += n
            }
        }
    }

    static func readLineFrame(
        fd: Int32,
        maxFrameBytes: Int,
        readOp: (Int32, UnsafeMutableRawPointer?, Int) -> Int = Darwin.read
    ) throws -> Data {
        var buffer = Data()
        var chunk = [UInt8](repeating: 0, count: 8192)
        while true {
            let n = chunk.withUnsafeMutableBytes { rawBuf in
                readOp(fd, rawBuf.baseAddress, rawBuf.count)
            }
            if n < 0 {
                let err = errno
                if err == EINTR {
                    continue
                }
                if err == EAGAIN || err == EWOULDBLOCK {
                    throw PlumeClientError.connectionFailed("read() timed out: errno \(err)")
                }
                throw PlumeClientError.connectionFailed("read() failed: errno \(err)")
            }
            if n == 0 {
                break
            }
            if let nlOffset = chunk[0..<n].firstIndex(of: 0x0A) {
                let frameLength = buffer.count + nlOffset
                guard frameLength <= maxFrameBytes else {
                    throw PlumeClientError.invalidResponse(
                        "Unix socket response frame exceeds \(maxFrameBytes) bytes"
                    )
                }
                buffer.append(contentsOf: chunk[0..<nlOffset])
                return buffer
            }
            guard buffer.count + n <= maxFrameBytes else {
                throw PlumeClientError.invalidResponse(
                    "Unix socket response frame exceeds \(maxFrameBytes) bytes"
                )
            }
            buffer.append(contentsOf: chunk[0..<n])
        }
        if !buffer.isEmpty {
            return buffer
        }
        throw PlumeClientError.invalidResponse("EOF before response")
    }
}

final class UnixRpcRunner: @unchecked Sendable {
    static let defaultTimeoutSeconds: TimeInterval = 60.0
    static let defaultMaxFrameBytes: Int = 16 * 1024 * 1024

    private let path: String
    private let payload: Data
    private let timeoutSeconds: TimeInterval
    private let maxFrameBytes: Int
    private let lock = NSLock()
    private var activeFd: Int32 = -1
    private var cancelled = false

    init(
        path: String,
        payload: Data,
        timeoutSeconds: TimeInterval = UnixRpcRunner.defaultTimeoutSeconds,
        maxFrameBytes: Int = UnixRpcRunner.defaultMaxFrameBytes
    ) {
        self.path = path
        self.payload = payload
        self.timeoutSeconds = timeoutSeconds
        self.maxFrameBytes = maxFrameBytes
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let fd = activeFd
        if fd >= 0 {
            _ = Darwin.shutdown(fd, SHUT_RDWR)
        }
        lock.unlock()
    }

    private func isCancelled() -> Bool {
        lock.lock()
        let value = cancelled
        lock.unlock()
        return value
    }

    func start(continuation: CheckedContinuation<Data, Error>) {
        if isCancelled() {
            continuation.resume(throwing: CancellationError())
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            do {
                let response = try executeRpc()
                if isCancelled() {
                    continuation.resume(throwing: CancellationError())
                } else {
                    continuation.resume(returning: response)
                }
            } catch {
                if isCancelled() {
                    continuation.resume(throwing: CancellationError())
                } else {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func executeRpc() throws -> Data {
        if isCancelled() {
            throw CancellationError()
        }
        let fd = try connectUnixSocket(
            path: path,
            receiveTimeoutSeconds: timeoutSeconds,
            sendTimeoutSeconds: timeoutSeconds
        )

        lock.lock()
        if cancelled {
            lock.unlock()
            Darwin.close(fd)
            throw CancellationError()
        }
        activeFd = fd
        lock.unlock()

        defer {
            lock.lock()
            let fdToClose = activeFd
            activeFd = -1
            lock.unlock()
            if fdToClose >= 0 {
                Darwin.close(fdToClose)
            }
        }

        var framed = payload
        framed.append(0x0A)
        try UnixSocketIO.writeAll(fd: fd, data: framed)
        return try UnixSocketIO.readLineFrame(fd: fd, maxFrameBytes: maxFrameBytes)
    }
}

final class UnixEventRunner: @unchecked Sendable {
    static let defaultMaxFrameBytes: Int = 16 * 1024 * 1024

    private let path: String
    private let maxFrameBytes: Int
    private let continuation: AsyncStream<DaemonEvent>.Continuation
    private let lock = NSLock()
    private var activeFd: Int32 = -1
    private var cancelled = false

    init(
        path: String,
        maxFrameBytes: Int = UnixEventRunner.defaultMaxFrameBytes,
        continuation: AsyncStream<DaemonEvent>.Continuation
    ) {
        self.path = path
        self.maxFrameBytes = maxFrameBytes
        self.continuation = continuation
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let fd = activeFd
        if fd >= 0 {
            _ = Darwin.shutdown(fd, SHUT_RDWR)
        }
        lock.unlock()
    }

    private func isCancelled() -> Bool {
        lock.lock()
        let value = cancelled
        lock.unlock()
        return value
    }

    func start(done: CheckedContinuation<Void, Never>) {
        if isCancelled() {
            done.resume()
            return
        }
        DispatchQueue.global(qos: .utility).async { [self] in
            defer { done.resume() }
            if isCancelled() { return }

            guard let fd = try? connectUnixSocket(
                path: path,
                receiveTimeoutSeconds: nil,
                sendTimeoutSeconds: UnixRpcRunner.defaultTimeoutSeconds
            ) else { return }

            lock.lock()
            if cancelled {
                lock.unlock()
                Darwin.close(fd)
                return
            }
            activeFd = fd
            lock.unlock()

            defer {
                lock.lock()
                let fdToClose = activeFd
                activeFd = -1
                lock.unlock()
                if fdToClose >= 0 {
                    Darwin.close(fdToClose)
                }
            }

            let sub = (#"{"id":"sub","method":"events.subscribe","params":{}}"# + "\n").data(using: .utf8)!
            guard (try? UnixSocketIO.writeAll(fd: fd, data: sub)) != nil else { return }

            var buffer = Data()
            var sawAck = false
            var chunk = [UInt8](repeating: 0, count: 8192)
            while !isCancelled() {
                let n = Darwin.read(fd, &chunk, chunk.count)
                if n < 0 {
                    if errno == EINTR && !isCancelled() { continue }
                    break
                }
                if n == 0 { break }

                var sliceStart = 0
                var oversized = false
                while let nlIndex = chunk[sliceStart..<n].firstIndex(of: 0x0A) {
                    let pieceLen = nlIndex - sliceStart
                    if buffer.count + pieceLen > maxFrameBytes {
                        oversized = true
                        break
                    }
                    let line: Data
                    if buffer.isEmpty {
                        line = Data(chunk[sliceStart..<nlIndex])
                    } else {
                        buffer.append(contentsOf: chunk[sliceStart..<nlIndex])
                        line = buffer
                        buffer.removeAll(keepingCapacity: true)
                    }
                    if !sawAck {
                        sawAck = true
                    } else if !line.isEmpty {
                        continuation.yield(DaemonEvent.decode(from: line))
                    }
                    sliceStart = nlIndex + 1
                }
                if oversized {
                    break
                }
                let remainderLen = n - sliceStart
                if remainderLen > 0 {
                    if buffer.count + remainderLen > maxFrameBytes {
                        break
                    }
                    buffer.append(contentsOf: chunk[sliceStart..<n])
                }
            }
        }
    }
}
