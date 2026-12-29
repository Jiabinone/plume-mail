import Foundation
import PlumeClient

@MainActor
final class DaemonLauncher {
    private var process: Process?

    func ensureLocalDaemonRunning(socketPath: String, demoMode: Bool) async {
        if FileManager.default.fileExists(atPath: socketPath) {
            let probe = PlumeAPIClient(config: .localSocket(path: socketPath))
            if (try? await probe.status()) != nil {
                return
            }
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

        if let logHandle = openDaemonLogHandle(socketPath: socketPath) {
            proc.standardOutput = logHandle
            proc.standardError = logHandle
        } else {
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
        }
        do {
            try proc.run()
            self.process = proc
            for _ in 0..<30 {
                try? await Task.sleep(nanoseconds: 100_000_000)
                if FileManager.default.fileExists(atPath: socketPath) {
                    return
                }
            }
        } catch {
            // Will show offline banner and allow manual reconnect
        }
    }

    func terminateIfOwned() {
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
