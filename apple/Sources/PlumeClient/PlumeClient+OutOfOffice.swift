import Foundation
import PlumeModels

private struct EmptyOutOfOfficeParams: Encodable, Sendable {}

private struct GetOutOfOfficeParams: Encodable, Sendable {
    let account_id: String
}

private struct SetOutOfOfficeParams: Encodable, Sendable {
    let config: OutOfOfficeConfig
}

private struct PreviewOutOfOfficeParams: Encodable, Sendable {
    let account_id: String
    let config: OutOfOfficeConfig?
    let limit: Int
}

private struct ListOutOfOfficeLogParams: Encodable, Sendable {
    let account_id: String
    let limit: Int
}

private struct ClearOutOfOfficeLogParams: Encodable, Sendable {
    let account_id: String
    let sender_addr: String?
}

private struct ListOutOfOfficeResponse: Decodable, Sendable {
    let configs: [OutOfOfficeConfig]
}

private struct ListOutOfOfficeLogResponse: Decodable, Sendable {
    let entries: [OutOfOfficeReplyLogEntry]
}

private struct ClearOutOfOfficeLogResponse: Decodable, Sendable {
    let removed: Int
}

extension PlumeAPIClient {
    /// Lists all persisted per-account Out-of-Office responder configurations.
    public func listOutOfOffice() async throws -> [OutOfOfficeConfig] {
        let response: ListOutOfOfficeResponse = try await call(
            method: "accounts.list_ooo",
            params: EmptyOutOfOfficeParams()
        )
        return response.configs
    }

    /// Fetches the Out-of-Office configuration for a single account (returning a disabled default if unset).
    public func getOutOfOffice(accountId: String) async throws -> OutOfOfficeConfig {
        try await call(
            method: "accounts.get_ooo",
            params: GetOutOfOfficeParams(account_id: accountId)
        )
    }

    /// Validates and saves an account's Out-of-Office configuration.
    public func setOutOfOffice(_ config: OutOfOfficeConfig) async throws -> OutOfOfficeConfig {
        try await call(
            method: "accounts.set_ooo",
            params: SetOutOfOfficeParams(config: config)
        )
    }

    /// Runs a read-only RFC 3834 dry-run preview against recent inbox messages for `accountId`.
    public func previewOutOfOffice(
        accountId: String,
        config: OutOfOfficeConfig? = nil,
        limit: Int = 20
    ) async throws -> OutOfOfficePreviewReport {
        try await call(
            method: "accounts.preview_ooo",
            params: PreviewOutOfOfficeParams(account_id: accountId, config: config, limit: limit)
        )
    }

    /// Lists recent Out-of-Office cooldown audit log entries for `accountId`.
    public func listOutOfOfficeLog(
        accountId: String,
        limit: Int = 50
    ) async throws -> [OutOfOfficeReplyLogEntry] {
        let response: ListOutOfOfficeLogResponse = try await call(
            method: "accounts.list_ooo_log",
            params: ListOutOfOfficeLogParams(account_id: accountId, limit: limit)
        )
        return response.entries
    }

    /// Clears a single sender's cooldown entry, or all entries for `accountId` when `senderAddr` is `nil`.
    @discardableResult
    public func clearOutOfOfficeLog(
        accountId: String,
        senderAddr: String? = nil
    ) async throws -> Int {
        let response: ClearOutOfOfficeLogResponse = try await call(
            method: "accounts.clear_ooo_log",
            params: ClearOutOfOfficeLogParams(account_id: accountId, sender_addr: senderAddr)
        )
        return response.removed
    }
}
