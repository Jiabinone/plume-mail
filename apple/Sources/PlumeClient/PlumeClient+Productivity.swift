import Foundation
import PlumeModels

extension PlumeAPIClient {
    // MARK: - TempMail & Subscriptions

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
}
