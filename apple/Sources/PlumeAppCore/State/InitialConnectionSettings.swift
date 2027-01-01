import Foundation

struct InitialConnectionSettings {
    let socketPath: String
    let mode: String

    init(demo: Bool, environment: [String: String], savedSocket: String?, savedMode: String?, home: String) {
        if let explicit = environment["PLUME_SOCKET"] {
            socketPath = explicit
            mode = "local"
            return
        }

        let dataHome = environment["PLUME_HOME"].flatMap {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0
        }
        let directory = dataHome ?? (home + "/.plume")
        let local = (directory as NSString).appendingPathComponent("plume.sock")
        // 指定独立目录的演示不能复用已保存的本地服务或远程账号。
        if demo && dataHome != nil {
            socketPath = local
            mode = "local"
        } else {
            socketPath = savedSocket ?? local
            mode = savedMode ?? "local"
        }
    }
}
