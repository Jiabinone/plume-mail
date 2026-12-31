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
    private var config: ConnectionConfig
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

    // MARK: - High-Level Typed API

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

    public func listMessages(
        smartFolder: SmartFolder? = nil,
        accountId: String? = nil,
        folder: String? = nil,
        unreadOnly: Bool = false,
        categoryFilter: String? = nil,
        labelId: String? = nil,
        limit: Int = 50
    ) async throws -> [MessageSummary] {
        struct P: Encodable, Sendable {
            let smart_folder: SmartFolder?
            let account_id: String?
            let folder: String?
            let unread_only: Bool
            let category_filter: String?
            let label_id: String?
            let limit: Int
        }
        let trimmedLabelId = labelId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveLabelId = (trimmedLabelId?.isEmpty == false) ? trimmedLabelId : nil
        return try await call(
            method: "messages.list",
            params: P(
                smart_folder: smartFolder,
                account_id: accountId,
                folder: folder,
                unread_only: unreadOnly,
                category_filter: categoryFilter,
                label_id: effectiveLabelId,
                limit: limit
            )
        )
    }

    public func readMessage(id: String, allowRemote: Bool = false) async throws -> MessageDetail {
        struct P: Encodable, Sendable { let message_id: String; let allow_remote: Bool }
        return try await call(method: "messages.read", params: P(message_id: id, allow_remote: allowRemote))
    }

    public func getThread(messageId: String) async throws -> [MessageSummary] {
        struct P: Encodable, Sendable { let message_id: String }
        return try await call(method: "messages.thread", params: P(message_id: messageId))
    }

    public func searchMessages(query: String, accountId: String? = nil, remote: Bool = false, limit: Int = 40) async throws -> [MessageSummary] {
        struct P: Encodable, Sendable {
            let query: String
            let account_id: String?
            let remote: Bool
            let limit: Int
        }
        return try await call(method: "messages.search", params: P(query: query, account_id: accountId, remote: remote, limit: limit))
    }

    public func setFlags(
        messageId: String,
        read: Bool? = nil,
        starred: Bool? = nil,
        needsReply: Bool? = nil,
        pinned: Bool? = nil
    ) async throws -> MessageSummary {
        struct F: Encodable, Sendable {
            let read: Bool?
            let starred: Bool?
            let needs_reply: Bool?
            let pinned: Bool?
        }
        struct P: Encodable, Sendable { let message_id: String; let flags: F }
        return try await call(
            method: "messages.set_flags",
            params: P(message_id: messageId, flags: F(read: read, starred: starred, needs_reply: needsReply, pinned: pinned))
        )
    }

    public func moveMessage(messageId: String, toFolder: String) async throws -> MessageSummary {
        struct P: Encodable, Sendable { let message_id: String; let to_folder: String }
        return try await call(method: "messages.move", params: P(message_id: messageId, to_folder: toFolder))
    }

    public func setMessageCategory(
        messageId: String,
        category: MailCategory,
        applyToSender: Bool = false
    ) async throws -> MessageSummary {
        struct P: Encodable, Sendable {
            let message_id: String
            let category: MailCategory
            let apply_to_sender: Bool
        }
        return try await call(
            method: "messages.set_category",
            params: P(message_id: messageId, category: category, apply_to_sender: applyToSender)
        )
    }

    public func deleteMessage(messageId: String) async throws -> MessageSummary {
        struct P: Encodable, Sendable { let message_id: String }
        return try await call(method: "messages.delete", params: P(message_id: messageId))
    }

    public func batchDeleteMessages(messageIds: [String]) async throws -> Int {
        struct P: Encodable, Sendable { let message_ids: [String] }
        struct R: Decodable, Sendable { let count: Int }
        let res: R = try await call(method: "messages.batch_delete", params: P(message_ids: messageIds))
        return res.count
    }

    public func batchMoveMessages(messageIds: [String], toFolder: String) async throws -> Int {
        struct P: Encodable, Sendable { let message_ids: [String]; let to_folder: String }
        struct R: Decodable, Sendable { let count: Int }
        let res: R = try await call(
            method: "messages.batch_move",
            params: P(message_ids: messageIds, to_folder: toFolder)
        )
        return res.count
    }

    public func batchSetFlags(
        messageIds: [String],
        read: Bool? = nil,
        starred: Bool? = nil,
        needsReply: Bool? = nil,
        pinned: Bool? = nil
    ) async throws -> Int {
        struct P: Encodable, Sendable {
            let message_ids: [String]
            let read: Bool?
            let starred: Bool?
            let needs_reply: Bool?
            let pinned: Bool?
        }
        struct R: Decodable, Sendable { let count: Int }
        let res: R = try await call(
            method: "messages.batch_set_flags",
            params: P(message_ids: messageIds, read: read, starred: starred, needs_reply: needsReply, pinned: pinned)
        )
        return res.count
    }

    public func emptyTrash(accountId: String? = nil) async throws -> Int {
        struct P: Encodable, Sendable { let account_id: String? }
        struct R: Decodable, Sendable { let deleted: Int }
        let res: R = try await call(method: "messages.empty_trash", params: P(account_id: accountId))
        return res.deleted
    }

    public func snoozeMessage(messageId: String, untilTs: Int64) async throws -> MessageSummary {
        struct P: Encodable, Sendable { let message_id: String; let until_ts: Int64 }
        return try await call(method: "snooze.set", params: P(message_id: messageId, until_ts: untilTs))
    }

    public func cancelSnooze(messageId: String) async throws -> MessageSummary {
        struct P: Encodable, Sendable { let message_id: String }
        return try await call(method: "snooze.cancel", params: P(message_id: messageId))
    }

    public func setFollowUp(messageId: String, remindAtTs: Int64) async throws -> MessageSummary {
        struct P: Encodable, Sendable { let message_id: String; let remind_at_ts: Int64 }
        return try await call(method: "followup.set", params: P(message_id: messageId, remind_at_ts: remindAtTs))
    }

    public func dismissFollowUp(messageId: String) async throws -> MessageSummary {
        struct P: Encodable, Sendable { let message_id: String }
        return try await call(method: "followup.dismiss", params: P(message_id: messageId))
    }

    public func saveDraft(
        accountId: String,
        replaceUid: UInt32?,
        to: [EmailAddress],
        cc: [EmailAddress] = [],
        bcc: [EmailAddress] = [],
        subject: String,
        textBody: String
    ) async throws -> DraftSavedResult {
        struct P: Encodable, Sendable {
            let account_id: String
            let replace_uid: UInt32?
            let to: [EmailAddress]
            let cc: [EmailAddress]
            let bcc: [EmailAddress]
            let subject: String
            let text_body: String
        }
        return try await call(
            method: "drafts.save",
            params: P(
                account_id: accountId,
                replace_uid: replaceUid,
                to: to,
                cc: cc,
                bcc: bcc,
                subject: subject,
                text_body: textBody
            )
        )
    }

    public func enqueueSend(
        accountId: String,
        to: [EmailAddress],
        cc: [EmailAddress] = [],
        bcc: [EmailAddress] = [],
        subject: String,
        textBody: String,
        inReplyTo: String? = nil,
        references: [String] = [],
        attachments: [OutboxAttachmentRef] = [],
        undoWindowSecs: UInt64? = nil,
        sendAtTs: Int64? = nil,
        followUpAfterSecs: UInt64? = nil
    ) async throws -> OutboxItem {
        struct P: Encodable, Sendable {
            let account_id: String
            let idempotency_key: String
            let to: [EmailAddress]
            let cc: [EmailAddress]
            let bcc: [EmailAddress]
            let subject: String
            let text_body: String
            let in_reply_to: String?
            let references: [String]
            let attachments: [OutboxAttachmentRef]
            let undo_window_secs: UInt64?
            let send_at_ts: Int64?
            let follow_up_after_secs: UInt64?
        }
        return try await call(
            method: "send.enqueue",
            params: P(
                account_id: accountId,
                idempotency_key: UUID().uuidString,
                to: to,
                cc: cc,
                bcc: bcc,
                subject: subject,
                text_body: textBody,
                in_reply_to: inReplyTo,
                references: references,
                attachments: attachments,
                undo_window_secs: undoWindowSecs,
                send_at_ts: sendAtTs,
                follow_up_after_secs: followUpAfterSecs
            )
        )
    }

    public func cancelSend(outboxId: String) async throws -> OutboxItem {
        struct P: Encodable, Sendable { let outbox_id: String }
        return try await call(method: "send.cancel", params: P(outbox_id: outboxId))
    }

    public func listOutbox(pendingOnly: Bool = false) async throws -> [OutboxItem] {
        struct P: Encodable, Sendable { let pending_only: Bool }
        return try await call(method: "outbox.list", params: P(pending_only: pendingOnly))
    }

    public func listOtps() async throws -> [OtpRecord] {
        try await callEmpty(method: "otp.list")
    }

    public func listAttachments(
        category: AttachmentCategory = .all,
        accountId: String? = nil,
        query: String? = nil,
        limit: Int = 100,
        offset: Int = 0
    ) async throws -> [IndexedAttachmentItem] {
        struct P: Encodable, Sendable {
            let category: String?
            let account_id: String?
            let query: String?
            let limit: Int
            let offset: Int
        }
        let trimmedQuery = query?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveQuery = (trimmedQuery?.isEmpty == false) ? trimmedQuery : nil
        return try await call(
            method: "attachments.list",
            params: P(
                category: category.rpcCategoryFilter,
                account_id: accountId,
                query: effectiveQuery,
                limit: limit,
                offset: offset
            )
        )
    }

    public func downloadAttachment(messageId: String, partId: String) async throws -> AttachmentDownloadResult {
        struct P: Encodable, Sendable { let message_id: String; let part_id: String }
        return try await call(method: "attachments.download", params: P(message_id: messageId, part_id: partId))
    }

    public func uploadAttachment(
        filename: String,
        contentType: String,
        data: Data
    ) async throws -> UploadAttachmentResult {
        guard data.count <= ComposeAttachmentLimits.maxTotalBytes else {
            throw PlumeClientError.attachmentTooLarge(maxBytes: ComposeAttachmentLimits.maxTotalBytes)
        }
        let resolvedContentType = contentType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? ComposeAttachment.inferContentType(forFilename: filename)
            : contentType

        switch config {
        case .localSocket:
            struct P: Encodable, Sendable {
                let filename: String
                let content_type: String
                let data_base64: String
            }
            return try await call(
                method: "attachments.upload",
                params: P(
                    filename: filename,
                    content_type: resolvedContentType,
                    data_base64: data.base64EncodedString()
                )
            )
        case .remoteHTTP(let baseURL, let token):
            return try await uploadAttachmentOverHTTP(
                baseURL: baseURL,
                token: token,
                filename: filename,
                contentType: resolvedContentType,
                data: data
            )
        }
    }

    public func deleteAttachment(uploadId: String) async throws -> Bool {
        struct P: Encodable, Sendable { let upload_id: String }
        struct Res: Decodable, Sendable { let deleted: Bool }
        let res: Res = try await call(method: "attachments.delete", params: P(upload_id: uploadId))
        return res.deleted
    }

    public func trustSender(_ address: String) async throws {
        struct P: Encodable, Sendable { let sender_address: String }
        struct Res: Decodable, Sendable { let trusted: Bool }
        let _: Res = try await call(method: "privacy.trust_sender", params: P(sender_address: address))
    }

    public func untrustSender(_ address: String) async throws {
        struct P: Encodable, Sendable { let sender_address: String }
        struct Res: Decodable, Sendable { let trusted: Bool }
        let _: Res = try await call(method: "privacy.untrust_sender", params: P(sender_address: address))
    }

    public func listTrustedSenders() async throws -> [String] {
        try await callEmpty(method: "privacy.list_trusted")
    }

    public func getSenderPreference(senderAddr: String) async throws -> SenderPreference? {
        struct P: Encodable, Sendable { let sender_addr: String }
        struct Res: Decodable, Sendable { let preference: SenderPreference? }
        let res: Res = try await call(method: "sender_prefs.get", params: P(sender_addr: senderAddr))
        return res.preference
    }

    public func listSenderPreferences() async throws -> [SenderPreference] {
        try await callEmpty(method: "sender_prefs.list")
    }

    public func upsertSenderPreference(_ preference: SenderPreference) async throws -> SenderPreference? {
        struct P: Encodable, Sendable { let preference: SenderPreference }
        struct Res: Decodable, Sendable { let preference: SenderPreference? }
        let res: Res = try await call(method: "sender_prefs.upsert", params: P(preference: preference))
        return res.preference
    }

    public func setSenderVip(senderAddr: String, isVip: Bool) async throws -> SenderPreference? {
        struct P: Encodable, Sendable {
            let sender_addr: String
            let is_vip: Bool
        }
        struct Res: Decodable, Sendable { let preference: SenderPreference? }
        let res: Res = try await call(
            method: "senders.set_vip",
            params: P(sender_addr: senderAddr, is_vip: isVip)
        )
        return res.preference
    }

    public func deleteSenderPreference(senderAddr: String) async throws -> Bool {
        struct P: Encodable, Sendable { let sender_addr: String }
        struct Res: Decodable, Sendable { let deleted: Bool }
        let res: Res = try await call(method: "sender_prefs.delete", params: P(sender_addr: senderAddr))
        return res.deleted
    }

    public func aiSummarize(messageId: String, outputLanguage: String? = nil) async throws -> AiSummaryResult {
        struct P: Encodable, Sendable { let message_id: String; let output_language: String? }
        return try await call(method: "ai.summarize", params: P(message_id: messageId, output_language: outputLanguage))
    }

    public func aiSummarizeStream(
        messageId: String,
        outputLanguage: String? = nil,
        streamId: String? = nil
    ) async throws -> AiSummarizeStreamResult {
        struct P: Encodable, Sendable {
            let message_id: String
            let output_language: String?
            let stream_id: String?
        }
        return try await call(
            method: "ai.summarize_stream",
            params: P(message_id: messageId, output_language: outputLanguage, stream_id: streamId)
        )
    }

    public func aiDraftReplyStream(
        messageId: String,
        instruction: String? = nil,
        outputLanguage: String? = nil,
        streamId: String? = nil
    ) async throws -> AiDraftReplyStreamResult {
        struct P: Encodable, Sendable {
            let message_id: String
            let instruction: String?
            let output_language: String?
            let stream_id: String?
        }
        return try await call(
            method: "ai.draft_reply_stream",
            params: P(
                message_id: messageId,
                instruction: instruction,
                output_language: outputLanguage,
                stream_id: streamId
            )
        )
    }

    public func aiCancelStream(streamId: String) async throws -> AiCancelStreamResult {
        struct P: Encodable, Sendable { let stream_id: String }
        return try await call(method: "ai.cancel_stream", params: P(stream_id: streamId))
    }

    public func aiPolishTextStream(
        subject: String,
        body: String,
        style: ComposePolishStyle,
        includeSubject: Bool,
        streamId: String? = nil
    ) async throws -> AiPolishTextStreamResult {
        struct P: Encodable, Sendable {
            let subject: String
            let body: String
            let style: String
            let include_subject: Bool
            let stream_id: String?
        }
        return try await call(
            method: "ai.polish_text_stream",
            params: P(
                subject: subject,
                body: body,
                style: style.rawValue,
                include_subject: includeSubject,
                stream_id: streamId
            )
        )
    }

    public func aiTranslate(messageId: String, targetLanguage: String) async throws -> AiTranslateResult {
        struct P: Encodable, Sendable { let message_id: String; let target_language: String }
        return try await call(method: "ai.translate", params: P(message_id: messageId, target_language: targetLanguage))
    }

    public func aiTranslateText(subject: String, body: String, targetLanguage: String) async throws -> AiTranslateResult {
        struct P: Encodable, Sendable {
            let subject: String
            let body: String
            let target_language: String
        }
        return try await call(
            method: "ai.translate_text",
            params: P(subject: subject, body: body, target_language: targetLanguage)
        )
    }

    public func getTranslationCache(key: String) async throws -> String? {
        struct P: Encodable, Sendable { let key: String }
        struct Res: Decodable, Sendable { let content_json: String? }
        let res: Res = try await call(method: "translation.cache_get", params: P(key: key))
        return res.content_json
    }

    public func setTranslationCache(key: String, contentJson: String) async throws {
        struct P: Encodable, Sendable { let key: String; let content_json: String }
        struct Res: Decodable, Sendable { let ok: Bool }
        let _: Res = try await call(method: "translation.cache_set", params: P(key: key, content_json: contentJson))
    }

    public func aiExtractTodos(messageId: String, outputLanguage: String? = nil) async throws -> [AiTodoItem] {
        struct P: Encodable, Sendable { let message_id: String; let output_language: String? }
        return try await call(method: "ai.extract_todos", params: P(message_id: messageId, output_language: outputLanguage))
    }

    public func aiDraftReply(
        messageId: String,
        instruction: String? = nil,
        outputLanguage: String? = nil
    ) async throws -> AiDraftReplyResult {
        struct P: Encodable, Sendable {
            let message_id: String
            let instruction: String?
            let output_language: String?
        }
        return try await call(
            method: "ai.draft_reply",
            params: P(message_id: messageId, instruction: instruction, output_language: outputLanguage)
        )
    }

    public func aiClassifyMessage(
        messageId: String,
        outputLanguage: String? = nil
    ) async throws -> AiClassifyMessageResult {
        struct P: Encodable, Sendable {
            let message_id: String
            let output_language: String?
        }
        return try await call(
            method: "ai.classify_message",
            params: P(message_id: messageId, output_language: outputLanguage)
        )
    }

    public func aiListModels(config: AiConfig, apiKeyPlaintext: String? = nil) async throws -> [AiModelInfo] {
        struct P: Encodable, Sendable { let config: AiConfig; let api_key_plaintext: String? }
        let res: AiListModelsResult = try await call(
            method: "ai.list_models",
            params: P(config: config, api_key_plaintext: apiKeyPlaintext)
        )
        return res.models
    }

    public func aiDetectClis() async throws -> [AiCliInfo] {
        try await callEmpty(method: "ai.detect_clis")
    }

    public func aiTest(config: AiConfig, apiKeyPlaintext: String? = nil) async throws -> AiTestResult {
        struct P: Encodable, Sendable { let config: AiConfig; let api_key_plaintext: String? }
        return try await call(
            method: "ai.test",
            params: P(config: config, api_key_plaintext: apiKeyPlaintext)
        )
    }

    public func listTempAliases() async throws -> [TempAlias] {
        try await callEmpty(method: "tempmail.list")
    }

    public func createTempAlias(note: String? = nil, ttlSecs: UInt64 = 3600) async throws -> TempAlias {
        struct P: Encodable, Sendable { let note: String?; let ttl_secs: UInt64 }
        return try await call(method: "tempmail.create", params: P(note: note, ttl_secs: ttlSecs))
    }

    public func deleteTempAlias(id: String) async throws {
        struct P: Encodable, Sendable { let alias_id: String }
        struct Res: Decodable, Sendable { let deleted: Bool }
        let _: Res = try await call(method: "tempmail.delete", params: P(alias_id: id))
    }

    public func listTempMessages(aliasId: String) async throws -> [TempMessage] {
        struct P: Encodable, Sendable { let alias_id: String }
        return try await call(method: "tempmail.messages", params: P(alias_id: aliasId))
    }

    public func listSubscriptions() async throws -> [SubscriptionSenderSummary] {
        try await callEmpty(method: "subscriptions.list")
    }

    public func unsubscribeSender(
        senderAddr: String,
        messageId: String? = nil,
        archiveExisting: Bool = false
    ) async throws -> SubscriptionUnsubscribeResult {
        struct P: Encodable, Sendable {
            let sender_addr: String
            let message_id: String?
            let archive_existing: Bool
        }
        return try await call(
            method: "subscriptions.unsubscribe",
            params: P(sender_addr: senderAddr, message_id: messageId, archive_existing: archiveExisting)
        )
    }

    public func archiveSubscriptionSender(senderAddr: String) async throws -> SubscriptionArchiveSenderResult {
        struct P: Encodable, Sendable { let sender_addr: String }
        return try await call(
            method: "subscriptions.archive_sender",
            params: P(sender_addr: senderAddr)
        )
    }

    public func aiDigestSubscriptions(outputLanguage: String? = nil) async throws -> AiDigestSubscriptionsResult {
        struct P: Encodable, Sendable { let output_language: String? }
        return try await call(
            method: "ai.digest_subscriptions",
            params: P(output_language: outputLanguage)
        )
    }

    // MARK: - Smart Mail Rules

    public func listMailRules() async throws -> [MailRule] {
        try await callEmpty(method: "rules.list")
    }

    public func upsertMailRule(_ rule: MailRule) async throws -> MailRule {
        struct P: Encodable, Sendable { let rule: MailRule }
        return try await call(method: "rules.upsert", params: P(rule: rule))
    }

    public func deleteMailRule(id: String) async throws -> Bool {
        struct P: Encodable, Sendable { let rule_id: String }
        struct Res: Decodable, Sendable { let deleted: Bool }
        let res: Res = try await call(method: "rules.delete", params: P(rule_id: id))
        return res.deleted
    }

    public func previewMailRule(_ rule: MailRule, limit: Int = 8) async throws -> RulePreviewResult {
        struct P: Encodable, Sendable {
            let rule: MailRule
            let limit: Int
        }
        return try await call(method: "rules.preview", params: P(rule: rule, limit: limit))
    }

    public func runMailRule(id: String) async throws -> RuleRunResult {
        struct P: Encodable, Sendable { let rule_id: String }
        return try await call(method: "rules.run", params: P(rule_id: id))
    }

    public func aiParseMailRule(
        prompt: String,
        accountId: String? = nil,
        targetLanguage: String? = nil
    ) async throws -> AiParseRuleResult {
        struct P: Encodable, Sendable {
            let prompt: String
            let account_id: String?
            let target_language: String?
        }
        return try await call(
            method: "ai.parse_rule",
            params: P(prompt: prompt, account_id: accountId, target_language: targetLanguage)
        )
    }

    public func aiParseSearch(
        query: String,
        locale: String? = nil,
        todayDate: String? = nil
    ) async throws -> AiParseSearchResult {
        struct P: Encodable, Sendable {
            let query: String
            let locale: String?
            let today_date: String?
        }
        return try await call(
            method: "ai.parse_search",
            params: P(query: query, locale: locale, today_date: todayDate)
        )
    }

    // MARK: - Daily Briefing & Ask My Inbox

    public func aiDailyBriefing(
        locale: String? = nil,
        windowHours: Int? = nil,
        forceRefresh: Bool = false
    ) async throws -> AiDailyBriefingResult {
        struct P: Encodable, Sendable {
            let locale: String?
            let window_hours: Int?
            let force_refresh: Bool
        }
        return try await call(
            method: "ai.daily_briefing",
            params: P(locale: locale, window_hours: windowHours, force_refresh: forceRefresh)
        )
    }

    public func aiAskInbox(
        question: String,
        accountId: String? = nil,
        locale: String? = nil
    ) async throws -> AiAskInboxResult {
        struct P: Encodable, Sendable {
            let question: String
            let account_id: String?
            let locale: String?
        }
        return try await call(
            method: "ai.ask_inbox",
            params: P(question: question, account_id: accountId, locale: locale)
        )
    }

    // MARK: - Saved Smart Views, Reply Templates & Sender Dossier

    public func listSavedSearches() async throws -> [SavedSearch] {
        try await callEmpty(method: "saved_searches.list")
    }

    public func upsertSavedSearch(_ savedSearch: SavedSearch) async throws -> SavedSearch {
        struct P: Encodable, Sendable { let saved_search: SavedSearch }
        return try await call(method: "saved_searches.upsert", params: P(saved_search: savedSearch))
    }

    public func deleteSavedSearch(id: String) async throws -> Bool {
        struct P: Encodable, Sendable { let id: String }
        struct Res: Decodable, Sendable { let deleted: Bool }
        let res: Res = try await call(method: "saved_searches.delete", params: P(id: id))
        return res.deleted
    }

    public func listReplyTemplates() async throws -> [ReplyTemplate] {
        try await callEmpty(method: "templates.list")
    }

    public func upsertReplyTemplate(_ template: ReplyTemplate) async throws -> ReplyTemplate {
        struct P: Encodable, Sendable { let template: ReplyTemplate }
        return try await call(method: "templates.upsert", params: P(template: template))
    }

    public func deleteReplyTemplate(id: String) async throws -> Bool {
        struct P: Encodable, Sendable { let id: String }
        struct Res: Decodable, Sendable { let deleted: Bool }
        let res: Res = try await call(method: "templates.delete", params: P(id: id))
        return res.deleted
    }

    public func recordReplyTemplateUse(id: String) async throws -> ReplyTemplate {
        struct P: Encodable, Sendable { let id: String }
        return try await call(method: "templates.record_use", params: P(id: id))
    }

    public func getSenderProfile(senderAddr: String, recentLimit: Int = 5) async throws -> SenderProfile {
        struct P: Encodable, Sendable {
            let sender_addr: String
            let recent_limit: Int
        }
        return try await call(
            method: "senders.profile",
            params: P(sender_addr: senderAddr, recent_limit: recentLimit)
        )
    }

    // MARK: - Custom Color Labels

    public func listLabels() async throws -> [MailLabel] {
        try await callEmpty(method: "labels.list")
    }

    public func upsertLabel(_ label: MailLabel) async throws -> MailLabel {
        struct P: Encodable, Sendable { let label: MailLabel }
        return try await call(method: "labels.upsert", params: P(label: label))
    }

    public func deleteLabel(id: String) async throws {
        struct P: Encodable, Sendable { let id: String }
        struct Res: Decodable, Sendable { let deleted: Bool }
        let _: Res = try await call(method: "labels.delete", params: P(id: id))
    }

    public func setMessageLabels(messageId: String, labelIds: [String]) async throws -> [MailLabel] {
        struct P: Encodable, Sendable {
            let message_id: String
            let label_ids: [String]
        }
        return try await call(
            method: "messages.set_labels",
            params: P(message_id: messageId, label_ids: labelIds)
        )
    }

    public func batchSetMessageLabels(
        messageIds: [String],
        addLabelIds: [String] = [],
        removeLabelIds: [String] = []
    ) async throws -> Int {
        struct P: Encodable, Sendable {
            let message_ids: [String]
            let add_label_ids: [String]
            let remove_label_ids: [String]
        }
        struct Res: Decodable, Sendable { let updated: Int }
        let res: Res = try await call(
            method: "messages.batch_set_labels",
            params: P(
                message_ids: messageIds,
                add_label_ids: addLabelIds,
                remove_label_ids: removeLabelIds
            )
        )
        return res.updated
    }

    // MARK: - Thread Mute / Ignore

    public func setThreadMuted(threadId: String, muted: Bool) async throws -> Bool {
        struct P: Encodable, Sendable {
            let thread_id: String
            let muted: Bool
        }
        struct Res: Decodable, Sendable {
            let muted: Bool
        }
        let res: Res = try await call(
            method: "threads.set_muted",
            params: P(thread_id: threadId, muted: muted)
        )
        return res.muted
    }

    public func listMutedThreads() async throws -> [String] {
        try await callEmpty(method: "threads.list_muted")
    }

    // MARK: - Sync Health & Local Storage Diagnostics

    public func syncHealth() async throws -> SyncHealthReport {
        try await callEmpty(method: "sync.health")
    }

    public func storageStats() async throws -> StorageBreakdown {
        try await callEmpty(method: "storage.stats")
    }

    public func pruneStorageCache(
        olderThanDays: UInt32? = nil,
        includeAiCache: Bool? = nil,
        aiCacheOnly: Bool? = nil
    ) async throws -> CachePruneResult {
        struct P: Encodable, Sendable {
            let older_than_days: UInt32?
            let include_ai_cache: Bool?
            let ai_cache_only: Bool?
        }
        return try await call(
            method: "storage.prune_cache",
            params: P(
                older_than_days: olderThanDays,
                include_ai_cache: includeAiCache,
                ai_cache_only: aiCacheOnly
            )
        )
    }

    public func vacuumStorage() async throws -> VacuumResult {
        try await callEmpty(method: "storage.vacuum")
    }

    // MARK: - Offline Mutation Queue

    public func offlineQueueList() async throws -> OfflineQueueSnapshot {
        try await callEmpty(method: "offline_queue.list")
    }

    public func offlineQueueRetryNow(mutationId: String? = nil) async throws -> OfflineQueueSnapshot {
        struct P: Encodable, Sendable {
            let mutation_id: String?
        }
        return try await call(
            method: "offline_queue.retry_now",
            params: P(mutation_id: mutationId)
        )
    }

    public func offlineQueueDiscard(mutationId: String) async throws -> OfflineQueueSnapshot {
        struct P: Encodable, Sendable {
            let mutation_id: String
        }
        return try await call(
            method: "offline_queue.discard",
            params: P(mutation_id: mutationId)
        )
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

    private func uploadAttachmentOverHTTP(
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
