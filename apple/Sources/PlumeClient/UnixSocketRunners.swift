import Darwin
import Foundation
import PlumeModels

private func connectUnixSocket(path: String) throws -> Int32 {
    let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    guard fd >= 0 else {
        throw PlumeClientError.connectionFailed("socket() failed: errno \(errno)")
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
    let res = withUnsafePointer(to: &addr) { ptr in
        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
            Darwin.connect(fd, sa, addrLen)
        }
    }
    guard res == 0 else {
        let err = errno
        Darwin.close(fd)
        throw PlumeClientError.connectionFailed("connect(\(path)) failed: errno \(err)")
    }
    return fd
}

private func writeAll(fd: Int32, data: Data) throws {
    try data.withUnsafeBytes { rawBuf in
        guard let base = rawBuf.baseAddress else { return }
        var sent = 0
        while sent < data.count {
            let n = Darwin.write(fd, base.advanced(by: sent), data.count - sent)
            if n <= 0 {
                throw PlumeClientError.connectionFailed("write() failed: errno \(errno)")
            }
            sent += n
        }
    }
}

final class UnixRpcRunner: @unchecked Sendable {
    private let path: String
    private let payload: Data
    private let continuation: CheckedContinuation<Data, Error>

    init(path: String, payload: Data, continuation: CheckedContinuation<Data, Error>) {
        self.path = path
        self.payload = payload
        self.continuation = continuation
    }

    func start() {
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            do {
                let fd = try connectUnixSocket(path: path)
                defer { Darwin.close(fd) }

                var framed = payload
                framed.append(0x0A)
                try writeAll(fd: fd, data: framed)

                var buffer = Data()
                var chunk = [UInt8](repeating: 0, count: 8192)
                while true {
                    let n = Darwin.read(fd, &chunk, chunk.count)
                    if n < 0 {
                        throw PlumeClientError.connectionFailed("read() failed: errno \(errno)")
                    }
                    if n == 0 {
                        break
                    }
                    buffer.append(contentsOf: chunk[0..<n])
                    if let nl = buffer.firstIndex(of: 0x0A) {
                        continuation.resume(returning: Data(buffer.prefix(upTo: nl)))
                        return
                    }
                }
                if !buffer.isEmpty {
                    continuation.resume(returning: buffer)
                } else {
                    continuation.resume(throwing: PlumeClientError.invalidResponse("EOF before response"))
                }
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}

final class UnixEventRunner: @unchecked Sendable {
    private let path: String
    private let continuation: AsyncStream<DaemonEvent>.Continuation
    private let done: CheckedContinuation<Void, Never>

    init(
        path: String,
        continuation: AsyncStream<DaemonEvent>.Continuation,
        done: CheckedContinuation<Void, Never>
    ) {
        self.path = path
        self.continuation = continuation
        self.done = done
    }

    func start() {
        DispatchQueue.global(qos: .utility).async { [self] in
            defer { done.resume() }
            guard let fd = try? connectUnixSocket(path: path) else { return }
            defer { Darwin.close(fd) }

            let sub = (#"{"id":"sub","method":"events.subscribe","params":{}}"# + "\n").data(using: .utf8)!
            guard (try? writeAll(fd: fd, data: sub)) != nil else { return }

            var buffer = Data()
            var sawAck = false
            var chunk = [UInt8](repeating: 0, count: 8192)
            while true {
                let n = Darwin.read(fd, &chunk, chunk.count)
                if n <= 0 { break }
                buffer.append(contentsOf: chunk[0..<n])
                while let nl = buffer.firstIndex(of: 0x0A) {
                    let line = Data(buffer.prefix(upTo: nl))
                    buffer.removeSubrange(...nl)
                    if !sawAck {
                        sawAck = true
                        continue
                    }
                    if !line.isEmpty {
                        continuation.yield(DaemonEvent.decode(from: line))
                    }
                }
            }
        }
    }
}
