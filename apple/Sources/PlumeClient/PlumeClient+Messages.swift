import Foundation
import PlumeModels

extension PlumeAPIClient {
    // MARK: - Messages, Triage & Flags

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

    // MARK: - Drafts, Outbox & OTP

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

    // MARK: - Attachments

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

    // MARK: - Privacy & Sender Preferences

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
}
