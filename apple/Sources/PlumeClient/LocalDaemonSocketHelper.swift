import Foundation

public enum LocalDaemonSocketHelper {
    /// Checks if a live Plume daemon is already responding on `socketPath`.
    /// If a stale, unreachable socket file exists on disk, removes it so a new daemon can bind cleanly.
    /// Returns `true` when an existing daemon is already healthy and no launch is needed.
    public static func prepareSocketForLaunch(socketPath: String) async -> Bool {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: socketPath, isDirectory: &isDir), !isDir.boolValue else {
            return false
        }

        let probe = PlumeAPIClient(config: .localSocket(path: socketPath))
        if (try? await probe.status()) != nil {
            return true
        }

        // Socket file exists on disk but refused/failed status probe: remove stale socket before spawning.
        try? FileManager.default.removeItem(atPath: socketPath)
        return false
    }

    /// Waits until a daemon listening on `socketPath` successfully answers a `status` RPC,
    /// rather than trusting `fileExists` alone (which false-positives on stale socket files).
    public static func waitUntilDaemonReady(
        socketPath: String,
        timeoutSeconds: TimeInterval = 15.0,
        pollIntervalMilliseconds: UInt64 = 100,
        isProcessRunning: @Sendable () -> Bool = { true }
    ) async -> Bool {
        let probe = PlumeAPIClient(config: .localSocket(path: socketPath))
        let deadline = Date().addingTimeInterval(max(0, timeoutSeconds))
        let sleepNanos = max(UInt64(10), pollIntervalMilliseconds) * 1_000_000

        while true {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: socketPath, isDirectory: &isDir),
               !isDir.boolValue,
               (try? await probe.status()) != nil {
                return true
            }
            if !isProcessRunning() {
                return false
            }
            if Date() >= deadline {
                return false
            }
            try? await Task.sleep(nanoseconds: sleepNanos)
        }
    }
}
