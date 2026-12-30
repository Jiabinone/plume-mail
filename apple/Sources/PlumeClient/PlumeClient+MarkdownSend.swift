import Foundation
import PlumeModels

public struct RichSendParams: Encodable, Sendable, Equatable {
    public let accountId: String
    public let idempotencyKey: String
    public let to: [EmailAddress]
    public let cc: [EmailAddress]
    public let bcc: [EmailAddress]
    public let subject: String
    public let textBody: String
    public let htmlBody: String?
    public let inReplyTo: String?
    public let references: [String]
    public let attachments: [OutboxAttachmentRef]
    public let undoWindowSecs: UInt64?
    public let sendAtTs: Int64?
    public let followUpAfterSecs: UInt64?

    enum CodingKeys: String, CodingKey {
        case to, cc, bcc, subject, references, attachments
        case accountId = "account_id"
        case idempotencyKey = "idempotency_key"
        case textBody = "text_body"
        case htmlBody = "html_body"
        case inReplyTo = "in_reply_to"
        case undoWindowSecs = "undo_window_secs"
        case sendAtTs = "send_at_ts"
        case followUpAfterSecs = "follow_up_after_secs"
    }

    public init(
        accountId: String,
        idempotencyKey: String = UUID().uuidString,
        to: [EmailAddress],
        cc: [EmailAddress] = [],
        bcc: [EmailAddress] = [],
        subject: String,
        textBody: String,
        htmlBody: String? = nil,
        inReplyTo: String? = nil,
        references: [String] = [],
        attachments: [OutboxAttachmentRef] = [],
        undoWindowSecs: UInt64? = nil,
        sendAtTs: Int64? = nil,
        followUpAfterSecs: UInt64? = nil
    ) {
        self.accountId = accountId
        self.idempotencyKey = idempotencyKey
        self.to = to
        self.cc = cc
        self.bcc = bcc
        self.subject = subject
        self.textBody = textBody
        self.htmlBody = htmlBody
        self.inReplyTo = inReplyTo
        self.references = references
        self.attachments = attachments
        self.undoWindowSecs = undoWindowSecs
        self.sendAtTs = sendAtTs
        self.followUpAfterSecs = followUpAfterSecs
    }
}

extension PlumeAPIClient {
    public func enqueueRichSend(
        accountId: String,
        to: [EmailAddress],
        cc: [EmailAddress] = [],
        bcc: [EmailAddress] = [],
        subject: String,
        textBody: String,
        htmlBody: String? = nil,
        inReplyTo: String? = nil,
        references: [String] = [],
        attachments: [OutboxAttachmentRef] = [],
        undoWindowSecs: UInt64? = nil,
        sendAtTs: Int64? = nil,
        followUpAfterSecs: UInt64? = nil
    ) async throws -> OutboxItem {
        let params = RichSendParams(
            accountId: accountId,
            idempotencyKey: UUID().uuidString,
            to: to,
            cc: cc,
            bcc: bcc,
            subject: subject,
            textBody: textBody,
            htmlBody: htmlBody,
            inReplyTo: inReplyTo,
            references: references,
            attachments: attachments,
            undoWindowSecs: undoWindowSecs,
            sendAtTs: sendAtTs,
            followUpAfterSecs: followUpAfterSecs
        )
        return try await call(method: "send.enqueue", params: params)
    }
}
