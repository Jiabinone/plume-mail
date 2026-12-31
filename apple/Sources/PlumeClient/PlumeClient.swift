import Foundation
import Network
import PlumeModels

public enum ConnectionConfig: Sendable, Equatable {
    case localSocket(path: String)
    case remoteHTTP(baseURL: URL, token: String)

    public static var defaultLocal: ConnectionConfig {
        let home = ProcessInfo.processInfo.environment["PLUME_HOME"]
            ?? (NSHomeDirectory() + "/.plume")
        return .localSocket(path: home + "/plume.sock")
    }
}

public enum PlumeClientError: Error, LocalizedError, Sendable {
    case connectionFailed(String)
    case invalidResponse(String)
    case rpc(RpcError)
    case unauthorized
    case attachmentTooLarge(maxBytes: Int)

    public var errorDescription: String? {
        let locale = AppLanguage.system.resolveLocaleCode()
        switch self {
        case .connectionFailed(let m):
            return L10n.format("error.connection_failed", localeCode: locale, m)
        case .invalidResponse(let m):
            return L10n.format("error.invalid_response", localeCode: locale, m)
        case .rpc(let e):
            return e.message
        case .unauthorized:
            return L10n.string("error.unauthorized", localeCode: locale)
        case .attachmentTooLarge(let maxBytes):
            return L10n.format(
                "error.attachment_too_large",
                localeCode: locale,
                ComposeAttachment.formattedByteSize(maxBytes)
            )
        }
    }
}

private struct AnyEncodable: Encodable {
    private let encodeFn: (Encoder) throws -> Void
    init<T: Encodable>(_ value: T) {
        self.encodeFn = { try value.encode(to: $0) }
    }
    func encode(to encoder: Encoder) throws {
        try encodeFn(encoder)
    }
}

private struct EmptyParams: Encodable, Sendable {}

private struct RawRpcRequest<P: Encodable>: Encodable {
    let id: String
    let method: String
    let params: P
}

private struct RawRpcResponse<R: Decodable>: Decodable {
    let id: String
    let result: R?
    let error: RpcError?
}

public actor PlumeAPIClient {
    internal var config: ConnectionConfig
    private let session: URLSession
    private let localSocketTimeoutSeconds: TimeInterval
    private let localSocketMaxFrameBytes: Int

    public init(config: ConnectionConfig = .defaultLocal) {
        self.config = config
        self.localSocketTimeoutSeconds = UnixRpcRunner.defaultTimeoutSeconds
        self.localSocketMaxFrameBytes = UnixRpcRunner.defaultMaxFrameBytes
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        self.session = URLSession(configuration: cfg)
    }

    internal init(
        config: ConnectionConfig,
        localSocketTimeoutSeconds: TimeInterval,
        localSocketMaxFrameBytes: Int = UnixRpcRunner.defaultMaxFrameBytes
    ) {
        self.config = config
        self.localSocketTimeoutSeconds = localSocketTimeoutSeconds
        self.localSocketMaxFrameBytes = localSocketMaxFrameBytes
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        self.session = URLSession(configuration: cfg)
    }

    public func updateConfig(_ newConfig: ConnectionConfig) {
        self.config = newConfig
    }

    public func currentConfig() -> ConnectionConfig {
        config
    }

    public func call<P: Encodable & Sendable, R: Decodable & Sendable>(
        method: String,
        params: P
    ) async throws -> R {
        let req = RawRpcRequest(id: UUID().uuidString, method: method, params: params)
        let payload = try JSONEncoder().encode(req)

        let respData: Data
        switch config {
        case .localSocket(let path):
            respData = try await sendOverUnixSocket(path: path, payload: payload)
        case .remoteHTTP(let baseURL, let token):
            respData = try await sendOverHTTP(baseURL: baseURL, token: token, payload: payload)
        }

        let decoded = try JSONDecoder().decode(RawRpcResponse<R>.self, from: respData)
        if let err = decoded.error {
            throw PlumeClientError.rpc(err)
        }
        guard let result = decoded.result else {
            throw PlumeClientError.invalidResponse("missing result for \(method)")
        }
        return result
    }

    public func callEmpty<R: Decodable & Sendable>(method: String) async throws -> R {
        return try await call(method: method, params: EmptyParams())
    }

    // MARK: - Status, Settings, Accounts & Folders

    public func status() async throws -> DaemonStatus {
        try await callEmpty(method: "status")
    }

    public func getSettings() async throws -> AppSettings {
        try await callEmpty(method: "get_settings")
    }

    public func updateSettings(_ settings: AppSettings, aiApiKey: String? = nil) async throws -> AppSettings {
        struct P: Encodable, Sendable {
            let settings: AppSettings
            let ai_api_key_plaintext: String?
        }
        return try await call(method: "update_settings", params: P(settings: settings, ai_api_key_plaintext: aiApiKey))
    }

    public func listPresets() async throws -> [ProviderPreset] {
        try await callEmpty(method: "accounts.presets")
    }

    public func listAccounts() async throws -> [AccountInfo] {
        try await callEmpty(method: "accounts.list")
    }

    public func startOAuth(
        provider: String,
        clientId: String,
        clientSecret: String? = nil,
        accountId: String,
        email: String? = nil,
        proxy: String? = nil,
        redirectPort: UInt16? = nil,
        flow: String? = nil
    ) async throws -> OAuthStartResult {
        struct P: Encodable, Sendable {
            let provider: String
            let client_id: String
            let client_secret: String?
            let account_id: String
            let email: String?
            let proxy: String?
            let redirect_port: UInt16?
            let flow: String?
        }
        return try await call(
            method: "oauth.start",
            params: P(
                provider: provider,
                client_id: clientId,
                client_secret: clientSecret,
                account_id: accountId,
                email: email,
                proxy: proxy,
                redirect_port: redirectPort,
                flow: flow
            )
        )
    }

    public func pollOAuthStatus(sessionId: String) async throws -> OAuthSessionStatus {
        struct P: Encodable, Sendable { let session_id: String }
        return try await call(method: "oauth.status", params: P(session_id: sessionId))
    }

    public func cancelOAuth(sessionId: String) async throws {
        struct P: Encodable, Sendable { let session_id: String }
        struct Res: Decodable, Sendable { let canceled: Bool }
        let _: Res = try await call(method: "oauth.cancel", params: P(session_id: sessionId))
    }

    public func getAccountConfig(id: String) async throws -> AccountConfig {
        struct P: Encodable, Sendable { let account_id: String }
        return try await call(method: "accounts.get", params: P(account_id: id))
    }

    public func upsertAccount(_ config: AccountConfig, secretPlaintext: String? = nil) async throws {
        struct P: Encodable, Sendable {
            let config: AccountConfig
            let secret_plaintext: String?
        }
        struct Res: Decodable, Sendable { let saved: Bool }
        let _: Res = try await call(method: "accounts.upsert", params: P(config: config, secret_plaintext: secretPlaintext))
    }

    public func testAccount(_ config: AccountConfig, secretPlaintext: String? = nil) async throws -> AccountTestResult {
        struct P: Encodable, Sendable {
            let config: AccountConfig
            let secret_plaintext: String?
        }
        return try await call(method: "accounts.test", params: P(config: config, secret_plaintext: secretPlaintext))
    }

    public func deleteAccount(id: String) async throws {
        struct P: Encodable, Sendable { let account_id: String }
        struct Res: Decodable, Sendable { let deleted: Bool }
        let _: Res = try await call(method: "accounts.delete", params: P(account_id: id))
    }

    public func syncAccount(id: String) async throws -> Int {
        struct P: Encodable, Sendable { let account_id: String }
        struct Res: Decodable, Sendable { let synced: Int }
        let res: Res = try await call(method: "accounts.sync_now", params: P(account_id: id))
        return res.synced
    }

    public func listFolders(accountId: String? = nil) async throws -> [FolderInfo] {
        struct P: Encodable, Sendable { let account_id: String? }
        return try await call(method: "folders.list", params: P(account_id: accountId))
    }

    public func syncFolder(accountId: String, folder: String, limit: Int? = nil) async throws -> Int {
        struct P: Encodable, Sendable { let account_id: String; let folder: String; let limit: Int? }
        struct Res: Decodable, Sendable { let synced: Int }
        let res: Res = try await call(method: "folders.sync", params: P(account_id: accountId, folder: folder, limit: limit))
        return res.synced
    }

    // MARK: - Transports

    private func sendOverHTTP(baseURL: URL, token: String, payload: Data) async throws -> Data {
        let url = baseURL.appendingPathComponent("rpc")
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = payload
        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse {
            if http.statusCode == 401 {
                throw PlumeClientError.unauthorized
            }
            if !(200...299).contains(http.statusCode) {
                throw PlumeClientError.connectionFailed("HTTP \(http.statusCode)")
            }
        }
        return data
    }

    internal func uploadAttachmentOverHTTP(
        baseURL: URL,
        token: String,
        filename: String,
        contentType: String,
        data: Data
    ) async throws -> UploadAttachmentResult {
        var comps = URLComponents(
            url: baseURL.appendingPathComponent("api/attachments/upload"),
            resolvingAgainstBaseURL: false
        )
        comps?.queryItems = [
            URLQueryItem(name: "filename", value: filename),
            URLQueryItem(name: "content_type", value: contentType),
        ]
        // URLComponents leaves '+' unescaped in query items, but Axum/serde_urlencoded
        // decodes '+' as a space in application/x-www-form-urlencoded queries.
        if let encodedQuery = comps?.percentEncodedQuery {
            comps?.percentEncodedQuery = encodedQuery.replacingOccurrences(of: "+", with: "%2B")
        }
        guard let url = comps?.url else {
            throw PlumeClientError.invalidResponse("invalid upload URL")
        }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        if !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        req.httpBody = data

        let (respData, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse {
            if http.statusCode == 401 {
                throw PlumeClientError.unauthorized
            }
            if http.statusCode == 413 {
                throw PlumeClientError.attachmentTooLarge(maxBytes: ComposeAttachmentLimits.maxTotalBytes)
            }
            if !(200...299).contains(http.statusCode) {
                throw PlumeClientError.connectionFailed("HTTP \(http.statusCode)")
            }
        }
        return try JSONDecoder().decode(UploadAttachmentResult.self, from: respData)
    }

    private func sendOverUnixSocket(path: String, payload: Data) async throws -> Data {
        let runner = UnixRpcRunner(
            path: path,
            payload: payload,
            timeoutSeconds: localSocketTimeoutSeconds,
            maxFrameBytes: localSocketMaxFrameBytes
        )
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                runner.start(continuation: continuation)
            }
        } onCancel: {
            runner.cancel()
        }
    }

    public func subscribeEvents() -> AsyncStream<DaemonEvent> {
        let cfg = self.config
        let urlSession = self.session
        return AsyncStream { continuation in
            let task = Task {
                var backoff: UInt64 = 1
                while !Task.isCancelled {
                    switch cfg {
                    case .localSocket(let path):
                        await Self.streamUnixEvents(path: path, continuation: continuation)
                    case .remoteHTTP(let baseURL, let token):
                        await Self.streamSSEEvents(baseURL: baseURL, token: token, session: urlSession, continuation: continuation)
                    }
                    if Task.isCancelled {
                        break
                    }
                    try? await Task.sleep(nanoseconds: backoff * 1_000_000_000)
                    backoff = min(backoff * 2, 15)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private static func streamUnixEvents(
        path: String,
        continuation: AsyncStream<DaemonEvent>.Continuation
    ) async {
        let runner = UnixEventRunner(path: path, continuation: continuation)
        await withTaskCancellationHandler {
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                runner.start(done: done)
            }
        } onCancel: {
            runner.cancel()
        }
    }

    private static func streamSSEEvents(
        baseURL: URL,
        token: String,
        session: URLSession,
        continuation: AsyncStream<DaemonEvent>.Continuation
    ) async {
        var comps = URLComponents(url: baseURL.appendingPathComponent("events"), resolvingAgainstBaseURL: false)
        if !token.isEmpty {
            comps?.queryItems = [URLQueryItem(name: "token", value: token)]
        }
        guard let url = comps?.url else { return }
        var req = URLRequest(url: url)
        if !token.isEmpty {
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        do {
            let (bytes, _) = try await session.bytes(for: req)
            for try await line in bytes.lines {
                if line.hasPrefix("data:") {
                    let payload = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                    if let data = payload.data(using: .utf8) {
                        continuation.yield(DaemonEvent.decode(from: data))
                    }
                }
            }
        } catch {
            // Reconnect loop handles retry
        }
    }
}
