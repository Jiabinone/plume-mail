import Darwin
import Foundation
import Testing
import PlumeModels
@testable import PlumeAppCore
import PlumeClient
@testable import PlumeApp

private func makeDeepLinkSocketPath(_ label: String) -> String {
    "/tmp/plume-dl-\(label)-\(UUID().uuidString.prefix(8)).sock"
}

private func bindDeepLinkSocket(at path: String) throws -> Int32 {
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

private func writeAllDeepLink(fd: Int32, data: Data) {
    data.withUnsafeBytes { rawBuf in
        guard let base = rawBuf.baseAddress else { return }
        var sent = 0
        while sent < data.count {
            let n = Darwin.write(fd, base.advanced(by: sent), data.count - sent)
            if n <= 0 { break }
            sent += n
        }
    }
}

private func startMockRpcServer(
    listenFd: Int32,
    handler: @escaping @Sendable (_ method: String, _ params: [String: Any]) -> Any?
) -> Thread {
    let thread = Thread {
        // 并行布局测试会较长时间占用主线程。由用例显式结束服务，避免空闲超时后无人应答。
        defer { Darwin.close(listenFd) }
        while !Thread.current.isCancelled {
            var pfd = pollfd(fd: listenFd, events: Int16(POLLIN), revents: 0)
            let pollRes = Darwin.poll(&pfd, 1, 100)
            if pollRes == 0 || (pollRes < 0 && errno == EINTR) { continue }
            guard pollRes > 0, pfd.revents & Int16(POLLIN) != 0 else { break }
            let conn = Darwin.accept(listenFd, nil, nil)
            if conn < 0 { break }
            var raw = Data()
            var buf = [UInt8](repeating: 0, count: 4096)
            while true {
                let n = Darwin.read(conn, &buf, buf.count)
                if n <= 0 { break }
                raw.append(contentsOf: buf[0..<n])
                if raw.contains(0x0A) { break }
            }
            if let line = raw.split(separator: 0x0A).first.map(Data.init),
               let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any],
               let id = obj["id"] as? String,
               let method = obj["method"] as? String {
                let params = obj["params"] as? [String: Any] ?? [:]
                let respObj: [String: Any]
                if let result = handler(method, params) {
                    respObj = ["id": id, "result": result]
                } else {
                    respObj = ["id": id, "error": ["code": -32004, "message": "not found"]]
                }
                if var data = try? JSONSerialization.data(withJSONObject: respObj) {
                    data.append(0x0A)
                    writeAllDeepLink(fd: conn, data: data)
                }
            }
            Darwin.close(conn)
        }
    }
    thread.start()
    return thread
}

@MainActor
private func makeDeepLinkTestStore(socketPath: String) async -> AppStore {
    setenv("PLUME_NO_HOTKEY", "1", 1)
    let store = AppStore()
    await store.client.updateConfig(.localSocket(path: socketPath))
    store.isConnected = true
    store.markAsReadDelay = .manual
    return store
}

private func sampleMessageSummaryDict(id: String, accountId: String) -> [String: Any] {
    [
        "id": id,
        "account_id": accountId,
        "folder_path": "INBOX",
        "uid": 101,
        "thread_id": "thr-\(id)",
        "subject": "Quarterly Roadmap",
        "from": ["name": "Alice", "address": "alice@example.com"],
        "to": [["name": "Me", "address": "me@example.com"]],
        "date_ts": 1_735_276_800,
        "snippet": "Roadmap review notes",
        "is_read": false,
        "is_starred": false,
        "is_draft": false,
        "has_attachments": false,
        "needs_reply": false,
    ]
}

@Suite("DeepLinkRouter Execution Tests")
struct DeepLinkRouterTests {
    @Test @MainActor func executeSmartViewSwitchesSelectionAndDismissesOverlays() async {
        let store = await makeDeepLinkTestStore(socketPath: makeDeepLinkSocketPath("smartview"))
        store.showCommandPalette = true
        store.showShortcutsSheet = true
        store.showBriefingSheet = true

        var openedMain = false
        var openedCompose = false

        await DeepLinkRouter.execute(
            .smartView(.needsReply),
            store: store,
            openComposeWindow: { openedCompose = true },
            openMainWindow: { openedMain = true }
        )

        #expect(openedMain == true)
        #expect(openedCompose == false)
        #expect(store.selection == .smart(.needsReply))
        #expect(store.showCommandPalette == false)
        #expect(store.showShortcutsSheet == false)
        #expect(store.showBriefingSheet == false)
    }

    @Test @MainActor func executeSearchAppliesQueryAndResetsFilters() async {
        let store = await makeDeepLinkTestStore(socketPath: makeDeepLinkSocketPath("search"))
        store.selection = .smart(.starred)
        store.unreadOnly = true
        store.remoteSearch = true
        store.inboxTriageFilter = .newsletters
        store.showCommandPalette = true

        var openedMain = false
        await DeepLinkRouter.execute(
            .search(query: "from:alice invoice"),
            store: store,
            openComposeWindow: {},
            openMainWindow: { openedMain = true }
        )

        #expect(openedMain == true)
        #expect(store.selection == .smart(.unifiedInbox))
        #expect(store.searchText == "from:alice invoice")
        #expect(store.unreadOnly == false)
        #expect(store.remoteSearch == false)
        #expect(store.inboxTriageFilter == .all)
        #expect(store.showCommandPalette == false)
    }

    @Test @MainActor func executeComposePopulatesDraftFieldsAndOpensComposeWindow() async {
        let store = await makeDeepLinkTestStore(socketPath: makeDeepLinkSocketPath("compose"))
        var openedCompose = false

        await DeepLinkRouter.execute(
            .compose(
                to: "alice@example.com",
                cc: "bob@example.com",
                bcc: "audit@example.com",
                subject: "Q4 Plan",
                body: "Hello team"
            ),
            store: store,
            openComposeWindow: { openedCompose = true }
        )

        #expect(openedCompose == true)
        #expect(store.composeState.to == "alice@example.com")
        #expect(store.composeState.cc == "bob@example.com")
        #expect(store.composeState.bcc == "audit@example.com")
        #expect(store.composeState.subject == "Q4 Plan")
        #expect(store.composeState.body.contains("Hello team"))
    }

    @Test @MainActor func handleRejectsInvalidUrlWithLocalizedError() async {
        let store = await makeDeepLinkTestStore(socketPath: makeDeepLinkSocketPath("invalid"))
        let invalidUrl = URL(string: "plume://unknown/route")!
        let handled = DeepLinkRouter.handle(
            invalidUrl,
            store: store,
            openComposeWindow: {}
        )

        #expect(handled == false)
        #expect(store.actionError != nil)
        #expect(store.actionError?.contains("plume://unknown/route") == true)
    }

    @Test @MainActor func executeMessageMatchesAccountIdAndRejectsMismatchedAccount() async throws {
        let sockPath = makeDeepLinkSocketPath("msg-acct")
        let listenFd = try bindDeepLinkSocket(at: sockPath)

        let server = startMockRpcServer(listenFd: listenFd) { method, _ in
            let summaryDict = sampleMessageSummaryDict(id: "msg-42", accountId: "acct-work")
            let detailDict: [String: Any] = [
                "summary": summaryDict,
                "cc": [],
                "references": [],
                "text_body": "Hello from work account",
                "blocked_remote_count": 0,
                "remote_allowed": false,
                "sender_trusted": false,
                "attachments": [],
            ]
            switch method {
            case "messages.read":
                return detailDict
            case "messages.list", "messages.thread":
                return [summaryDict]
            default:
                return [:]
            }
        }

        defer {
            server.cancel()
            unlink(sockPath)
        }
        let store = await makeDeepLinkTestStore(socketPath: sockPath)

        // 1. Matching accountId opens message cleanly
        await DeepLinkRouter.execute(
            .message(id: "msg-42", accountId: "acct-work"),
            store: store,
            openComposeWindow: {}
        )
        #expect(store.selectedDetail?.summary.id == "msg-42")
        #expect(store.selectedDetail?.summary.accountId == "acct-work")
        #expect(store.actionError == nil)

        // 2. Mismatched accountId rejects loaded message and reports error
        await DeepLinkRouter.execute(
            .message(id: "msg-42", accountId: "acct-personal"),
            store: store,
            openComposeWindow: {}
        )
        #expect(store.selectedDetail == nil)
        #expect(store.actionError != nil)
    }

    @Test @MainActor func executeMessageRejectsUnknownAccountBeforeFetching() async {
        let store = await makeDeepLinkTestStore(socketPath: makeDeepLinkSocketPath("unknown-acct"))
        store.accounts = [
            AccountInfo(
                id: "acct-work",
                displayName: "Work",
                email: EmailAddress(name: "Me", address: "me@work.example.com"),
                color: .indigo,
                protocolType: .imapSmtp,
                enabled: true,
                state: .idle,
                unreadCount: 0
            )
        ]

        await DeepLinkRouter.execute(
            .message(id: "msg-99", accountId: "acct-does-not-exist"),
            store: store,
            openComposeWindow: {}
        )

        #expect(store.selectedDetail == nil)
        #expect(store.actionError != nil)
    }
}
