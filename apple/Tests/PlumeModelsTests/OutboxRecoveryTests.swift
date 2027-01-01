import Foundation
import Testing
@testable import PlumeModels

private func makeOutboxItem(
    id: String,
    status: OutboxStatus,
    sendAtTs: Int64? = nil,
    undoUntilTs: Int64? = nil,
    createdAtTs: Int64 = 1_000,
    updatedAtTs: Int64 = 1_000,
    attempts: UInt32 = 1,
    lastError: String? = nil
) -> OutboxItem {
    OutboxItem(
        id: id,
        idempotencyKey: "key-\(id)",
        accountId: "work",
        subject: "Subject \(id)",
        to: [EmailAddress(name: "Bob", address: "bob@example.com")],
        status: status,
        undoUntilTs: undoUntilTs,
        sendAtTs: sendAtTs,
        attempts: attempts,
        lastError: lastError,
        createdAtTs: createdAtTs,
        updatedAtTs: updatedAtTs
    )
}

@Test func outboxFailureClassifierCoversAllSevenCategories() {
    #expect(OutboxFailureCategory.classify("535 5.7.8 Authentication credentials invalid — token expired") == .authentication)
    #expect(OutboxFailureCategory.classify("OAuth access denied (534)") == .authentication)

    #expect(OutboxFailureCategory.classify("421 Connection timed out waiting for smtp.example.com:465") == .networkTimeout)
    #expect(OutboxFailureCategory.classify("TLS handshake failed: connection reset by peer") == .networkTimeout)

    #expect(OutboxFailureCategory.classify("550 5.1.1 User unknown in virtual mailbox table") == .recipientRejected)
    #expect(OutboxFailureCategory.classify("553 Invalid address syntax") == .recipientRejected)

    #expect(OutboxFailureCategory.classify("552 5.3.4 Message size exceeds fixed maximum message size") == .messageTooLarge)
    #expect(OutboxFailureCategory.classify("Attachment exceeds server size limit") == .messageTooLarge)

    #expect(OutboxFailureCategory.classify("454 4.7.0 Too many login attempts, throttled") == .rateLimited)
    #expect(OutboxFailureCategory.classify("HTTP 429 rate limit exceeded") == .rateLimited)

    #expect(OutboxFailureCategory.classify("451 4.3.0 Temporary lookup failure, try again") == .serverTemporary)
    #expect(OutboxFailureCategory.classify("450 Requested mail action not taken: greylisted") == .serverTemporary)

    #expect(OutboxFailureCategory.classify(nil) == .unknown)
    #expect(OutboxFailureCategory.classify("   ") == .unknown)
    #expect(OutboxFailureCategory.classify("Unrecognized cosmic ray fault") == .unknown)
}

@Test func outboxFailureCategoryMetadataIsCompleteAndLocalized() {
    for category in OutboxFailureCategory.allCases {
        #expect(!category.iconName.isEmpty)
        let enTitle = category.localizedTitle(localeCode: "en")
        let zhTitle = category.localizedTitle(localeCode: "zh-Hans")
        let enHint = category.localizedHint(localeCode: "en")
        let zhHint = category.localizedHint(localeCode: "zh-Hans")
        #expect(!enTitle.isEmpty && enTitle != "outbox.recovery.category.\(category.rawValue).title")
        #expect(!zhTitle.isEmpty && zhTitle != "outbox.recovery.category.\(category.rawValue).title")
        #expect(!enHint.isEmpty && enHint != enTitle)
        #expect(!zhHint.isEmpty && zhHint != zhTitle)
    }

    #expect(OutboxFailureCategory.networkTimeout.isRetryRecommended)
    #expect(OutboxFailureCategory.rateLimited.isRetryRecommended)
    #expect(OutboxFailureCategory.serverTemporary.isRetryRecommended)
    #expect(!OutboxFailureCategory.authentication.isRetryRecommended)
    #expect(!OutboxFailureCategory.recipientRejected.isRetryRecommended)
    #expect(!OutboxFailureCategory.messageTooLarge.isRetryRecommended)
}

@Test func outboxQueuePartitionOrdersFailedFirstAndFiltersHiddenStates() {
    let items: [OutboxItem] = [
        makeOutboxItem(id: "canceled", status: .canceled, createdAtTs: 900),
        makeOutboxItem(id: "archived", status: .archivedInSent, createdAtTs: 950),
        makeOutboxItem(id: "sched-late", status: .scheduled, sendAtTs: 9_000, createdAtTs: 1_000),
        makeOutboxItem(id: "fail-old", status: .failed, createdAtTs: 1_100, updatedAtTs: 1_200, lastError: "421 timeout"),
        makeOutboxItem(id: "sched-soon", status: .scheduled, sendAtTs: 4_000, createdAtTs: 1_300),
        makeOutboxItem(id: "fail-new", status: .failed, createdAtTs: 1_400, updatedAtTs: 1_800, lastError: "535 auth"),
        makeOutboxItem(id: "queued", status: .queued, createdAtTs: 1_500),
    ]

    let partition = OutboxQueuePartition.partition(items)
    #expect(partition.failed.map(\.id) == ["fail-new", "fail-old"])
    #expect(partition.activePending.map(\.id) == ["queued", "sched-soon", "sched-late"])
    #expect(partition.allVisible.map(\.id) == ["fail-new", "fail-old", "queued", "sched-soon", "sched-late"])
}

@Test func outboxRequestResponseDecodesRustPayload() throws {
    let json = """
    {
      "item": {
        "id": "out-1",
        "idempotency_key": "idem-1",
        "account_id": "gmail",
        "subject": "Milestone",
        "to": [{ "name": "David", "address": "david@partner.dev" }],
        "status": "failed",
        "undo_until_ts": null,
        "send_at_ts": null,
        "attempts": 2,
        "last_error": "535 Authentication failed",
        "created_at_ts": 100,
        "updated_at_ts": 120
      },
      "request": {
        "account_id": "gmail",
        "idempotency_key": "idem-1",
        "to": [{ "name": "David", "address": "david@partner.dev" }],
        "cc": [{ "name": "Lin", "address": "lin@studio.example.com" }],
        "bcc": [],
        "subject": "Milestone",
        "text_body": "Hello team",
        "html_body": "<p>Hello team</p>",
        "in_reply_to": "<msg-0@partner.dev>",
        "references": ["<msg-0@partner.dev>"],
        "attachments": []
      }
    }
    """.data(using: .utf8)!

    let decoded = try JSONDecoder().decode(OutboxRequestResponse.self, from: json)
    #expect(decoded.item.id == "out-1")
    #expect(decoded.item.status == .failed)
    #expect(decoded.request.accountId == "gmail")
    #expect(decoded.request.to.map(\.address) == ["david@partner.dev"])
    #expect(decoded.request.cc.map(\.address) == ["lin@studio.example.com"])
    #expect(decoded.request.textBody == "Hello team")
    #expect(decoded.request.inReplyTo == "<msg-0@partner.dev>")
}

@Test func outboxRecoveryL10nEnAndZhParity() {
    let enKeys = Set(OutboxRecoveryL10n.enTable.keys)
    let zhKeys = Set(OutboxRecoveryL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = OutboxRecoveryL10n.enTable[key]!
        let zhVal = OutboxRecoveryL10n.zhHansTable[key]!
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enMatches = placeholderRegex.matches(
            in: enVal,
            range: NSRange(enVal.startIndex..., in: enVal)
        ).map { String(enVal[Range($0.range, in: enVal)!]) }
        let zhMatches = placeholderRegex.matches(
            in: zhVal,
            range: NSRange(zhVal.startIndex..., in: zhVal)
        ).map { String(zhVal[Range($0.range, in: zhVal)!]) }
        #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
    }
}
