import Foundation
import PlumeClient

@MainActor
package final class DaemonLauncher {
    package init() {}
    private var process: Process?

    package func ensureLocalDaemonRunning(socketPath: String, demoMode: Bool) async {
        if await LocalDaemonSocketHelper.prepareSocketForLaunch(socketPath: socketPath) {
            return
        }

        guard let binary = locateDaemonBinary() else {
            return
        }

        let proc = Process()
        proc.executableURL = binary
        var args = ["daemon", "--mode", "socket", "--socket", socketPath]
        if demoMode {
            args.append("--demo")
        }
        proc.arguments = args
        var env = ProcessInfo.processInfo.environment
        if env["RUST_LOG"] == nil {
            env["RUST_LOG"] = "info"
        }
        proc.environment = env

        let logHandle = openDaemonLogHandle(socketPath: socketPath)
        if let logHandle {
            proc.standardOutput = logHandle
            proc.standardError = logHandle
        } else {
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
        }
        do {
            do {
                // Close parent's duplicated log descriptor immediately after spawn (or failure)
                // so PlumeApp does not retain an open daemon.log FD across log rotations/restarts.
                defer { try? logHandle?.close() }
                try proc.run()
            }
            self.process = proc
            _ = await LocalDaemonSocketHelper.waitUntilDaemonReady(
                socketPath: socketPath,
                timeoutSeconds: 15.0,
                pollIntervalMilliseconds: 100,
                isProcessRunning: { proc.isRunning }
            )
        } catch {
            // Will show offline banner and allow manual reconnect
        }
    }

    package func terminateIfOwned() {
        if let proc = process, proc.isRunning {
            proc.terminate()
        }
        process = nil
    }

    private func openDaemonLogHandle(socketPath: String) -> FileHandle? {
        let dir = URL(fileURLWithPath: socketPath).deletingLastPathComponent()
        let logURL = dir.appendingPathComponent("daemon.log")
        let fm = FileManager.default
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        if let attrs = try? fm.attributesOfItem(atPath: logURL.path),
           let size = attrs[.size] as? NSNumber,
           size.int64Value > 5 * 1024 * 1024 {
            try? Data().write(to: logURL)
        }
        if !fm.fileExists(atPath: logURL.path) {
            fm.createFile(atPath: logURL.path, contents: nil)
        }
        guard let handle = try? FileHandle(forWritingTo: logURL) else {
            return nil
        }
        _ = try? handle.seekToEnd()
        return handle
    }

    private func locateDaemonBinary() -> URL? {
        let fm = FileManager.default
        var candidates: [URL] = []
        if let resURL = Bundle.main.resourceURL {
            candidates.append(resURL.appendingPathComponent("bin/plume"))
        }
        candidates.append(URL(fileURLWithPath: NSHomeDirectory() + "/.local/bin/plume"))
        candidates.append(URL(fileURLWithPath: "/usr/local/bin/plume"))
        candidates.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath + "/target/release/plume"))
        candidates.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath + "/target/debug/plume"))
        return candidates.first { fm.isExecutableFile(atPath: $0.path) }
    }
}
